// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

// The playground plays the part of a renderer: it owns host.slang and the scene, and lets the
// user's module change the shading through the IShaderHooks insertion points. Every layout it
// binds and every control it draws comes from SlangKit's reflection.

const $ = (id) => document.getElementById(id);

const state = {
  host: "",
  examples: [],
  example: null,
  lighting: "PhongLighting",
  geometry: "sphere",
  values: {},
  result: null,
  hookBlock: null,
  scene: null,
  busy: false,
  queued: false,
  nextId: 0,
  yaw: 0.5,
  pitch: 0.3,
  distance: 3.3,
  spin: 0,
  spinning: true,
  clock: performance.now(),
};

let worker = null;
let gpu = null;

// ---------------------------------------------------------------------------------------------
// Math, column-major like the matrices SlangKit's programs read.

function multiply(a, b) {
  const out = new Float32Array(16);
  for (let c = 0; c < 4; ++c)
    for (let r = 0; r < 4; ++r) {
      let sum = 0;
      for (let k = 0; k < 4; ++k) sum += a[k * 4 + r] * b[c * 4 + k];
      out[c * 4 + r] = sum;
    }
  return out;
}

function perspective(fovy, aspect, near, far) {
  const f = 1 / Math.tan(fovy / 2);
  const m = new Float32Array(16);
  m[0] = f / aspect;
  m[5] = f;
  m[10] = far / (near - far);
  m[11] = -1;
  m[14] = (near * far) / (near - far);
  return m;
}

function lookAt(eye, target, up) {
  const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
  const norm = (a) => {
    const l = Math.hypot(...a);
    return a.map((x) => x / l);
  };
  const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  const z = norm(sub(eye, target));
  const x = norm(cross(up, z));
  const y = cross(z, x);
  return new Float32Array([
    x[0], y[0], z[0], 0,
    x[1], y[1], z[1], 0,
    x[2], y[2], z[2], 0,
    -dot(x, eye), -dot(y, eye), -dot(z, eye), 1,
  ]);
}

function rotationY(angle) {
  const c = Math.cos(angle);
  const s = Math.sin(angle);
  return new Float32Array([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1]);
}

// ---------------------------------------------------------------------------------------------
// Geometry: position, normal and uv, interleaved, with outward faces counterclockwise.

function grid(columns, rows, point) {
  const vertices = [];
  for (let i = 0; i <= rows; ++i)
    for (let j = 0; j <= columns; ++j) {
      const { position, normal } = point(j / columns, i / rows);
      vertices.push(...position, ...normal, j / columns, i / rows);
    }
  const indices = [];
  const at = (i, j) => i * (columns + 1) + j;
  const stride = 8;
  const facesOut = (a, b, c) => {
    const p = (n) => vertices.slice(n * stride, n * stride + 3);
    const [pa, pb, pc] = [p(a), p(b), p(c)];
    const u = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]];
    const v = [pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]];
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const normal = vertices.slice(a * stride + 3, a * stride + 6);
    return n[0] * normal[0] + n[1] * normal[1] + n[2] * normal[2] >= 0;
  };
  const triangle = (a, b, c) => indices.push(...(facesOut(a, b, c) ? [a, b, c] : [a, c, b]));
  for (let i = 0; i < rows; ++i)
    for (let j = 0; j < columns; ++j) {
      triangle(at(i, j), at(i + 1, j), at(i, j + 1));
      triangle(at(i + 1, j), at(i + 1, j + 1), at(i, j + 1));
    }
  return { vertices: new Float32Array(vertices), indices: new Uint32Array(indices) };
}

const geometries = {
  sphere: () =>
    grid(96, 64, (u, v) => {
      const theta = Math.PI * v;
      const phi = 2 * Math.PI * u;
      const n = [Math.sin(theta) * Math.cos(phi), -Math.cos(theta), Math.sin(theta) * Math.sin(phi)];
      return { position: n, normal: n };
    }),
  torus: () =>
    grid(48, 128, (u, v) => {
      const theta = 2 * Math.PI * u;
      const phi = 2 * Math.PI * v;
      const n = [Math.cos(theta) * Math.cos(phi), Math.sin(theta), Math.cos(theta) * Math.sin(phi)];
      const ring = [0.78 * Math.cos(phi), 0, 0.78 * Math.sin(phi)];
      return { position: ring.map((x, k) => x + 0.34 * n[k]), normal: n };
    }),
};

// ---------------------------------------------------------------------------------------------
// Packing a value by the reflected layout: offset, stride between runs, components per run.

function packField(view, field, value) {
  const numbers = Array.isArray(value) ? value : [value];
  for (let run = 0; run < field.runs; ++run)
    for (let component = 0; component < field.width; ++component) {
      const n = numbers[run * field.width + component];
      if (n === undefined) continue;
      const offset = field.offset + run * field.stride + component * 4;
      if (offset + 4 > view.byteLength) continue;
      if (field.scalar === "float") view.setFloat32(offset, n, true);
      else if (field.scalar === "int") view.setInt32(offset, n, true);
      else if (field.scalar === "uint") view.setUint32(offset, n, true);
    }
}

// ---------------------------------------------------------------------------------------------
// WebGPU

async function initGpu() {
  if (!navigator.gpu) return null;
  const adapter = await navigator.gpu.requestAdapter();
  if (!adapter) return null;
  const device = await adapter.requestDevice();
  const canvas = $("view");
  const context = canvas.getContext("webgpu");
  const format = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format, alphaMode: "opaque" });
  device.lost.then((info) => setStatus(`The GPU device was lost: ${info.message}`, "error"));
  return { device, context, format, canvas, pipeline: null, groups: [], buffers: new Map(), mesh: null, depth: null };
}

function uploadGeometry() {
  if (!gpu) return;
  const { vertices, indices } = geometries[state.geometry]();
  const make = (data, usage) => {
    const buffer = gpu.device.createBuffer({ size: data.byteLength, usage: usage | GPUBufferUsage.COPY_DST });
    gpu.device.queue.writeBuffer(buffer, 0, data);
    return buffer;
  };
  gpu.mesh = {
    vertices: make(vertices, GPUBufferUsage.VERTEX),
    indices: make(indices, GPUBufferUsage.INDEX),
    count: indices.length,
  };
}

async function buildPipeline(result) {
  const device = gpu.device;
  const module = device.createShaderModule({ code: result.wgsl, label: "SlangKit output" });
  const info = await module.getCompilationInfo();
  const errors = info.messages.filter((m) => m.type === "error");
  if (errors.length) {
    const lines = errors.map((m) => `${m.lineNum}:${m.linePos} ${m.message}`).join("\n");
    return { ok: false, message: `The browser rejected the generated WGSL:\n${lines}` };
  }

  const visibility = GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT;
  const byGroup = [];
  const skipped = [];
  for (const binding of result.bindings) {
    if (binding.kind !== "uniform") {
      skipped.push(`${binding.name} (${binding.kind})`);
      continue;
    }
    (byGroup[binding.group] ??= []).push(binding);
  }
  const layouts = [];
  for (let g = 0; g < byGroup.length; ++g)
    layouts.push(
      device.createBindGroupLayout({
        entries: (byGroup[g] ?? []).map((b) => ({ binding: b.binding, visibility, buffer: { type: "uniform" } })),
      })
    );

  let pipeline;
  try {
    pipeline = await device.createRenderPipelineAsync({
      layout: device.createPipelineLayout({ bindGroupLayouts: layouts }),
      vertex: {
        module,
        entryPoint: "vertexMain",
        buffers: [
          {
            arrayStride: 32,
            attributes: [
              { shaderLocation: 0, offset: 0, format: "float32x3" },
              { shaderLocation: 1, offset: 12, format: "float32x3" },
              { shaderLocation: 2, offset: 24, format: "float32x2" },
            ],
          },
        ],
      },
      fragment: { module, entryPoint: "fragmentMain", targets: [{ format: gpu.format }] },
      primitive: { topology: "triangle-list", cullMode: "none" },
      depthStencil: { format: "depth24plus", depthWriteEnabled: true, depthCompare: "less" },
    });
  } catch (error) {
    return { ok: false, message: `WebGPU could not build the pipeline: ${error.message}` };
  }

  const buffers = new Map();
  const groups = layouts.map((layout, g) =>
    device.createBindGroup({
      layout,
      entries: (byGroup[g] ?? []).map((b) => {
        const size = Math.max(16, Math.ceil(b.sizeBytes / 16) * 16);
        const buffer = device.createBuffer({ size, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
        buffers.set(b.name, { buffer, bytes: new ArrayBuffer(size) });
        return { binding: b.binding, resource: { buffer } };
      }),
    })
  );
  gpu.pipeline = pipeline;
  gpu.groups = groups;
  gpu.buffers = buffers;
  const message = skipped.length ? `The playground binds only uniform blocks; it skipped ${skipped.join(", ")}.` : "";
  return { ok: true, message };
}

function resize() {
  const canvas = gpu.canvas;
  const scale = Math.min(window.devicePixelRatio || 1, 2);
  const width = Math.max(1, Math.round(canvas.clientWidth * scale));
  const height = Math.max(1, Math.round(canvas.clientHeight * scale));
  if (canvas.width !== width || canvas.height !== height || !gpu.depth) {
    canvas.width = width;
    canvas.height = height;
    gpu.depth?.destroy();
    gpu.depth = gpu.device.createTexture({
      size: [width, height],
      format: "depth24plus",
      usage: GPUTextureUsage.RENDER_ATTACHMENT,
    });
  }
}

function frame(now) {
  requestAnimationFrame(frame);
  const seconds = (now - state.clock) / 1000;
  if (state.spinning) state.spin += 0.004;
  if (!gpu || !gpu.pipeline || !gpu.mesh) return;
  resize();

  const aspect = gpu.canvas.width / gpu.canvas.height;
  const eye = [
    state.distance * Math.cos(state.pitch) * Math.sin(state.yaw),
    state.distance * Math.sin(state.pitch),
    state.distance * Math.cos(state.pitch) * Math.cos(state.yaw),
  ];
  const view = lookAt(eye, [0, 0, 0], [0, 1, 0]);
  const modelToView = multiply(view, rotationY(state.spin));
  const modelToClip = multiply(perspective(0.75, aspect, 0.1, 20), modelToView);

  const sceneValues = {
    modelToClip,
    modelToView,
    lightDirection: [0.45, 0.65, 0.62, 0],
    baseColor: [0.78, 0.78, 0.8, 1],
    specular: [0.45, 0.45, 0.45, 40],
  };
  const scene = gpu.buffers.get("scene");
  if (scene && state.scene) {
    const data = new DataView(scene.bytes);
    for (const field of state.scene.fields)
      if (field.name in sceneValues) packField(data, field, Array.from(sceneValues[field.name]));
    gpu.device.queue.writeBuffer(scene.buffer, 0, scene.bytes);
  }
  const hooks = state.hookBlock && gpu.buffers.get(state.hookBlock.name);
  if (hooks) {
    const data = new DataView(hooks.bytes);
    for (const field of state.hookBlock.fields) {
      const value = isClock(field) ? seconds : state.values[field.name];
      if (value !== undefined) packField(data, field, value);
    }
    gpu.device.queue.writeBuffer(hooks.buffer, 0, hooks.bytes);
  }

  const encoder = gpu.device.createCommandEncoder();
  const pass = encoder.beginRenderPass({
    colorAttachments: [
      {
        view: gpu.context.getCurrentTexture().createView(),
        clearValue: backgroundColor(),
        loadOp: "clear",
        storeOp: "store",
      },
    ],
    depthStencilAttachment: {
      view: gpu.depth.createView(),
      depthClearValue: 1,
      depthLoadOp: "clear",
      depthStoreOp: "store",
    },
  });
  pass.setPipeline(gpu.pipeline);
  gpu.groups.forEach((group, g) => pass.setBindGroup(g, group));
  pass.setVertexBuffer(0, gpu.mesh.vertices);
  pass.setIndexBuffer(gpu.mesh.indices, "uint32");
  pass.drawIndexed(gpu.mesh.count);
  pass.end();
  gpu.device.queue.submit([encoder.finish()]);
}

function backgroundColor() {
  const dark = document.documentElement.dataset.theme === "dark" ||
    (!document.documentElement.dataset.theme && matchMedia("(prefers-color-scheme: dark)").matches);
  return dark ? { r: 0.075, g: 0.08, b: 0.095, a: 1 } : { r: 0.93, g: 0.935, b: 0.945, a: 1 };
}

// ---------------------------------------------------------------------------------------------
// Controls generated from the parameter schema

const attribute = (field, name) => field.attributes.find((a) => a.name === name)?.arguments;
const isClock = (field) => field.name === "hooks.time" && field.scalar === "float" && field.width === 1;
const isColor = (field, label) =>
  field.scalar === "float" && field.width === 3 && field.runs === 1 && /colou?r|tint/i.test(`${field.name} ${label}`);

function defaultValue(field) {
  const preset = state.example?.values?.[field.name];
  if (preset !== undefined) return Array.isArray(preset) ? [...preset] : preset;
  const range = attribute(field, "Range")?.map(Number);
  const one = range ? (range[0] + range[1]) / 2 : 0.5;
  if (field.width === 1 && field.runs === 1) return one;
  return Array(field.width * field.runs).fill(isColor(field, "") ? 0.8 : one);
}

const toHex = (rgb) =>
  "#" + rgb.map((x) => Math.round(Math.min(Math.max(x, 0), 1) * 255).toString(16).padStart(2, "0")).join("");
const fromHex = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);

function buildControls(block) {
  const container = $("controls");
  container.replaceChildren();
  if (!block || !block.fields.length) {
    container.append(note("This module has no parameters. Add a field with [Range(0, 1)] to get a slider."));
    return;
  }
  for (const field of block.fields) {
    const label = attribute(field, "Label")?.[0] ?? field.name.replace(/^hooks\./, "");
    const range = attribute(field, "Range")?.map(Number) ?? [0, 1];
    const row = document.createElement("div");
    row.className = "control";
    const name = document.createElement("label");
    name.textContent = label;
    const source = document.createElement("code");
    source.className = "control-source";
    const attributes = field.attributes.map((a) => `[${a.name}(${a.arguments.map((x) => (isNaN(x) ? `"${x}"` : x)).join(", ")})]`);
    source.textContent = `${attributes.join(" ")} ${field.type} ${field.name.replace(/^hooks\./, "")}`.trim();

    if (isClock(field)) {
      row.append(name, source, note("Set from the page clock, in seconds."));
      container.append(row);
      continue;
    }
    if (!(field.name in state.values)) state.values[field.name] = defaultValue(field);
    const input = [];

    if (isColor(field, label)) {
      const picker = document.createElement("input");
      picker.type = "color";
      picker.value = toHex(state.values[field.name]);
      picker.addEventListener("input", () => (state.values[field.name] = fromHex(picker.value)));
      name.htmlFor = picker.id = `field-${field.name}`;
      input.push(picker);
    } else if (field.scalar === "float" && field.runs === 1) {
      const values = [].concat(state.values[field.name]);
      for (let c = 0; c < field.width; ++c) {
        const slider = document.createElement("input");
        slider.type = "range";
        slider.min = range[0];
        slider.max = range[1];
        slider.step = (range[1] - range[0]) / 200;
        slider.value = values[c];
        slider.setAttribute("aria-label", field.width > 1 ? `${label} ${"xyzw"[c]}` : label);
        slider.addEventListener("input", () => {
          if (field.width === 1) state.values[field.name] = Number(slider.value);
          else state.values[field.name][c] = Number(slider.value);
          readout.textContent = format(state.values[field.name]);
        });
        input.push(slider);
      }
    } else if ((field.scalar === "int" || field.scalar === "uint") && field.width === 1 && field.runs === 1) {
      const number = document.createElement("input");
      number.type = "number";
      number.step = 1;
      number.value = Math.round(state.values[field.name]);
      number.addEventListener("input", () => (state.values[field.name] = Number(number.value)));
      input.push(number);
    } else {
      row.append(name, source, note(`${field.type} is not editable here.`));
      container.append(row);
      continue;
    }
    const readout = document.createElement("output");
    readout.textContent = isColor(field, label) ? "" : format(state.values[field.name]);
    const inputs = document.createElement("div");
    inputs.className = "control-inputs";
    inputs.append(...input, readout);
    row.append(name, inputs, source);
    container.append(row);
  }
}

const format = (value) => [].concat(value).map((x) => Number(x).toFixed(2)).join(", ");

function note(text) {
  const p = document.createElement("p");
  p.className = "note";
  p.textContent = text;
  return p;
}

// ---------------------------------------------------------------------------------------------
// Compiling

function hookType(source) {
  return source.match(/struct\s+(\w+)\s*:\s*[^{]*\bIShaderHooks\b/)?.[1] ?? null;
}

function requestCompile() {
  if (!worker) return;
  if (state.busy) {
    state.queued = true;
    return;
  }
  const source = $("source").value;
  const type = hookType(source);
  const specializations = { ILightingModel: state.lighting };
  if (type) specializations.IShaderHooks = type;
  state.busy = true;
  setStatus("Compiling…", "busy");
  worker.postMessage({
    type: "compile",
    id: ++state.nextId,
    request: {
      source: state.host,
      entryPoints: ["vertexMain", "fragmentMain"],
      modules: type ? [source] : [],
      specializations,
      hostOwned: ["scene", "shading"],
      label: "playground",
    },
  });
}

async function compiled(result) {
  state.busy = false;
  const type = hookType($("source").value);
  if (!result.ok) {
    showOutputs(result, `Slang reported an error. The view keeps the last program that compiled.`);
    setStatus(`Compile failed after ${result.milliseconds.toFixed(0)} ms`, "error");
    selectTab("messages");
  } else {
    let message = type ? "" : "No struct in the module implements IShaderHooks, so the program uses DefaultHooks.";
    let usable = true;
    if (gpu) {
      const built = await buildPipeline(result);
      usable = built.ok;
      message = [message, built.message].filter(Boolean).join("\n\n");
    }
    if (usable) {
      state.result = result;
      state.scene = result.bindings.find((b) => b.name === "scene") ?? null;
      state.hookBlock = result.schema.blocks.find((b) => b.name === "hookBlock") ?? null;
      buildControls(state.hookBlock);
    } else {
      selectTab("messages");
    }
    showOutputs(result, message);
    const kb = (new TextEncoder().encode(result.wgsl).length / 1024).toFixed(1);
    setStatus(
      `Compiled in ${result.milliseconds.toFixed(0)} ms · ${kb} kB of WGSL · ${result.bindings.length} bindings` +
        (result.fromCache ? " · from cache" : ""),
      message ? "warn" : "ok"
    );
  }
  if (state.queued) {
    state.queued = false;
    requestCompile();
  }
}

function showOutputs(result, message) {
  if (result.ok) {
    $("out-wgsl").textContent = result.wgsl;
    $("out-bindings").textContent = JSON.stringify(result.bindings, null, 2);
    $("out-schema").textContent = JSON.stringify(result.schema, null, 2);
  }
  $("out-messages").textContent = [message, result.diagnostics].filter(Boolean).join("\n\n") || "No messages.";
}

function setStatus(text, kind) {
  const status = $("status");
  status.textContent = text;
  status.dataset.kind = kind;
}

function selectTab(name) {
  for (const tab of document.querySelectorAll("[role=tab]")) {
    const selected = tab.dataset.tab === name;
    tab.setAttribute("aria-selected", selected);
    tab.tabIndex = selected ? 0 : -1;
    $(`out-${tab.dataset.tab}`).hidden = !selected;
  }
}

// ---------------------------------------------------------------------------------------------
// Loading

async function fetchWithProgress(url, report) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`${url}: ${response.status}`);
  const total = Number(response.headers.get("content-length")) || 0;
  const reader = response.body.getReader();
  const chunks = [];
  let received = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    received += value.length;
    report(received, total);
  }
  const bytes = new Uint8Array(received);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.length;
  }
  return bytes.buffer;
}

async function loadExample(example) {
  state.example = example;
  state.values = {};
  $("source").value = await (await fetch(`examples/${example.file}`)).text();
  for (const button of document.querySelectorAll(".example"))
    button.setAttribute("aria-pressed", button.dataset.file === example.file);
  requestCompile();
}

function wireEditor() {
  const editor = $("source");
  let timer = 0;
  editor.addEventListener("input", () => {
    clearTimeout(timer);
    timer = setTimeout(requestCompile, 350);
  });
  editor.addEventListener("keydown", (event) => {
    if (event.key === "Tab" && !event.shiftKey) {
      event.preventDefault();
      editor.setRangeText("    ", editor.selectionStart, editor.selectionEnd, "end");
      editor.dispatchEvent(new Event("input"));
    } else if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault();
      clearTimeout(timer);
      requestCompile();
    }
  });
}

function wireView() {
  const canvas = $("view");
  let drag = null;
  canvas.addEventListener("pointerdown", (event) => {
    drag = { x: event.clientX, y: event.clientY };
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener("pointermove", (event) => {
    if (!drag) return;
    state.yaw -= (event.clientX - drag.x) * 0.008;
    state.pitch = Math.min(1.4, Math.max(-1.4, state.pitch + (event.clientY - drag.y) * 0.008));
    drag = { x: event.clientX, y: event.clientY };
  });
  canvas.addEventListener("pointerup", () => (drag = null));
  canvas.addEventListener(
    "wheel",
    (event) => {
      event.preventDefault();
      state.distance = Math.min(8, Math.max(1.8, state.distance * Math.exp(event.deltaY * 0.001)));
    },
    { passive: false }
  );
  $("spin").addEventListener("change", (event) => (state.spinning = event.target.checked));
  $("geometry").addEventListener("change", (event) => {
    state.geometry = event.target.value;
    uploadGeometry();
  });
  $("lighting").addEventListener("change", (event) => {
    state.lighting = event.target.value;
    requestCompile();
  });
  for (const tab of document.querySelectorAll("[role=tab]")) tab.addEventListener("click", () => selectTab(tab.dataset.tab));
}

async function main() {
  wireEditor();
  wireView();
  selectTab("wgsl");

  const [host, examples] = await Promise.all([
    fetch("host.slang").then((r) => r.text()),
    fetch("examples/index.json").then((r) => r.json()),
  ]);
  state.host = host;
  state.examples = examples;
  $("out-program").textContent = host;

  const list = $("examples");
  for (const example of examples) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "example";
    button.dataset.file = example.file;
    button.innerHTML = `<span>${example.title}</span><small>${example.hook}</small>`;
    button.addEventListener("click", () => loadExample(example));
    list.append(button);
  }

  try {
    gpu = await initGpu();
  } catch {
    gpu = null;
  }
  if (gpu) {
    uploadGeometry();
    requestAnimationFrame(frame);
  } else {
    $("no-gpu").hidden = false;
  }

  setStatus("Downloading the Slang compiler…", "busy");
  let wasm;
  try {
    wasm = await fetchWithProgress("slangkit.wasm", (received, total) => {
      const mb = (n) => (n / 1048576).toFixed(1);
      setStatus(
        total && received <= total
          ? `Downloading the Slang compiler: ${mb(received)} of ${mb(total)} MB`
          : `Downloading the Slang compiler: ${mb(received)} MB`,
        "busy"
      );
    });
  } catch (error) {
    setStatus(`Could not download the compiler: ${error.message}`, "error");
    return;
  }

  setStatus("Starting the Slang compiler…", "busy");
  worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
  worker.onmessage = ({ data }) => {
    if (data.type === "ready") {
      $("versions").textContent = `SlangKit ${data.version} · Slang ${data.slang}`;
      loadExample(examples.find((e) => e.file === "stripes.slang") ?? examples[0]);
    } else if (data.type === "failed") {
      setStatus(`The compiler did not start: ${data.message}`, "error");
    } else if (data.type === "compiled") {
      compiled(data.result);
    }
  };
  worker.postMessage({ type: "init", wasm }, [wasm]);
}

main();
