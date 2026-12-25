// Copyright 2026 Kitware, Inc.
// SPDX-License-Identifier: BSD-3-Clause

// The playground plays the part of two renderers. One owns host.slang and a mesh, and lets the
// user's module change the shading through the IShaderHooks insertion points. The other owns
// volume.slang, a cloud, a head phantom and an echo, and does the same through IVolumeShaderHooks.
// The module says which one it is for by the interface it implements. Every layout the page binds
// and every control it draws comes from SlangKit's reflection.

const $ = (id) => document.getElementById(id);

const programs = {
  surface: {
    file: "host.slang",
    hooks: "IShaderHooks",
    defaults: "DefaultHooks",
    hostOwned: ["scene"],
    view: { yaw: 0.5, pitch: 0.3, distance: 3.3 },
  },
  volume: {
    file: "volume.slang",
    hooks: "IVolumeShaderHooks",
    defaults: "DefaultVolumeShaderHooks",
    hostOwned: ["scene"],
    view: { yaw: 0.5, pitch: 0.06, distance: 2.2 },
  },
};

// The other stages of the surface program that a module may replace. One it leaves out keeps the
// renderer's own.
const stages = ["IMaterial", "ILightingModel", "INormalModifier", "ISurfaceOutput", "IVertexModifier"];

// Parameters the page fills or reads, by name and type, so a module gets them by declaring them.
// The ids are the ones host.slang writes, plus one, so 0 is nothing.
const pageParameters = {
  time: { type: "float", about: "Set from the page clock, in seconds." },
  pickedCell: { type: "uint", about: "The cell under the pointer, plus one, or 0." },
  pickedPoint: { type: "uint", about: "The point under the pointer, plus one, or 0." },
  pickedPosition: { type: "float3", about: "The position of the point under the pointer." },
};

const state = {
  hosts: {},
  program: "surface",
  pending: null,
  examples: [],
  example: null,
  lighting: "PhongLighting",
  geometry: "sphere",
  chosenGeometry: "sphere",
  dataset: "cloud",
  anisotropy: 0.7,
  values: {},
  result: null,
  blocks: [],
  scene: null,
  pointer: null,
  picked: { cell: 0, point: 0, position: [0, 0, 0] },
  busy: false,
  queued: false,
  nextId: 0,
  ...programs.surface.view,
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
// Geometry: a grid of quadrilateral cells with outward faces counterclockwise. The corners of a cell
// are vertices of their own, so each can carry the cell's id, its corner and the cell's four points:
// position, normal, uv and corner as floats, then the points and the cell as unsigned integers.

const vertexWords = 15;

function grid(columns, rows, point) {
  const points = [];
  for (let i = 0; i <= rows; ++i)
    for (let j = 0; j <= columns; ++j) points.push({ ...point(j / columns, i / rows), uv: [j / columns, i / rows] });

  const vertices = new ArrayBuffer(rows * columns * 4 * vertexWords * 4);
  const floats = new Float32Array(vertices);
  const words = new Uint32Array(vertices);
  const indices = [];
  const at = (i, j) => i * (columns + 1) + j;
  const facesOut = (a, b, c) => {
    const [pa, pb, pc] = [a, b, c].map((n) => points[n].position);
    const u = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]];
    const v = [pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]];
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const normal = points[a].normal;
    return n[0] * normal[0] + n[1] * normal[1] + n[2] * normal[2] >= 0;
  };
  for (let i = 0; i < rows; ++i)
    for (let j = 0; j < columns; ++j) {
      const cell = i * columns + j;
      const corners = [at(i, j), at(i, j + 1), at(i + 1, j), at(i + 1, j + 1)];
      corners.forEach((n, k) => {
        const start = (cell * 4 + k) * vertexWords;
        floats.set([...points[n].position, ...points[n].normal, ...points[n].uv, k & 1, k >> 1], start);
        words.set([...corners, cell], start + 10);
      });
      for (const triangle of [[0, 2, 1], [2, 3, 1]]) {
        const [a, b, c] = triangle;
        const out = facesOut(corners[a], corners[b], corners[c]);
        indices.push(...(out ? [a, b, c] : [a, c, b]).map((k) => cell * 4 + k));
      }
    }
  return { vertices, indices: new Uint32Array(indices), points };
}

// A tube around a (2, 3) torus knot, which passes in front of itself from every side.
function knot(u, v) {
  const center = (t) => {
    const r = 0.62 + 0.27 * Math.cos(3 * t);
    return [r * Math.cos(2 * t), 0.42 * Math.sin(3 * t), r * Math.sin(2 * t)];
  };
  const t = 2 * Math.PI * v;
  const h = 1e-3;
  const [before, here, after] = [center(t - h), center(t), center(t + h)];
  const unit = (a) => a.map((x) => x / Math.hypot(...a));
  const tangent = unit(after.map((x, k) => x - before[k]));
  const bend = after.map((x, k) => x - 2 * here[k] + before[k]);
  const along = bend.reduce((sum, x, k) => sum + x * tangent[k], 0);
  const n = unit(bend.map((x, k) => x - along * tangent[k]));
  const b = [
    tangent[1] * n[2] - tangent[2] * n[1],
    tangent[2] * n[0] - tangent[0] * n[2],
    tangent[0] * n[1] - tangent[1] * n[0],
  ];
  const angle = 2 * Math.PI * u;
  const normal = n.map((x, k) => Math.cos(angle) * x + Math.sin(angle) * b[k]);
  return { position: here.map((x, k) => x + 0.13 * normal[k]), normal };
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
  knot: () => grid(24, 288, knot),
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
  return {
    device,
    context,
    format,
    canvas,
    program: "surface",
    pipeline: null,
    groups: [],
    buffers: new Map(),
    mesh: null,
    depth: null,
    ids: null,
    pick: {
      buffer: device.createBuffer({ size: 256, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ }),
      busy: false,
    },
  };
}

function uploadGeometry() {
  if (!gpu) return;
  const { vertices, indices, points } = geometries[state.geometry]();
  const make = (data, usage) => {
    const buffer = gpu.device.createBuffer({ size: data.byteLength, usage: usage | GPUBufferUsage.COPY_DST });
    gpu.device.queue.writeBuffer(buffer, 0, data);
    return buffer;
  };
  gpu.mesh = {
    vertices: make(vertices, GPUBufferUsage.VERTEX),
    indices: make(indices, GPUBufferUsage.INDEX),
    count: indices.length,
    points,
  };
}

async function buildPipeline(result, program) {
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

  // The volume program draws one triangle over the view and finds its own rays, so it has no
  // vertex buffers and nothing to test depth against.
  const volume = program === "volume";
  const mesh = [
    {
      arrayStride: vertexWords * 4,
      attributes: [
        { shaderLocation: 0, offset: 0, format: "float32x3" },
        { shaderLocation: 1, offset: 12, format: "float32x3" },
        { shaderLocation: 2, offset: 24, format: "float32x2" },
        { shaderLocation: 3, offset: 32, format: "float32x2" },
        { shaderLocation: 4, offset: 40, format: "uint32x4" },
        { shaderLocation: 5, offset: 56, format: "uint32" },
      ],
    },
  ];
  const over = { srcFactor: "src-alpha", dstFactor: "one-minus-src-alpha" };
  const targets = volume
    ? [{ format: gpu.format }]
    : [{ format: gpu.format, blend: { color: over, alpha: over } }, { format: "rgba32uint" }];
  let pipeline;
  try {
    pipeline = await device.createRenderPipelineAsync({
      layout: device.createPipelineLayout({ bindGroupLayouts: layouts }),
      vertex: { module, entryPoint: "vertexMain", buffers: volume ? [] : mesh },
      fragment: { module, entryPoint: "fragmentMain", targets },
      primitive: { topology: "triangle-list", cullMode: "none" },
      depthStencil: {
        format: "depth24plus",
        depthWriteEnabled: !volume,
        depthCompare: volume ? "always" : "less",
      },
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
  gpu.program = program;
  gpu.pipeline = pipeline;
  gpu.groups = groups;
  gpu.buffers = buffers;
  const message = skipped.length ? `The playground binds only uniform blocks; it skipped ${skipped.join(", ")}.` : "";
  return { ok: true, message };
}

function resize() {
  const canvas = gpu.canvas;
  // Every pixel of the cloud is a ray march, so it is drawn at a lower pixel density than the mesh.
  const scale = Math.min(window.devicePixelRatio || 1, gpu.program === "volume" ? 1.5 : 2);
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
    gpu.ids?.destroy();
    gpu.ids = gpu.device.createTexture({
      size: [width, height],
      format: "rgba32uint",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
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
  const volume = gpu.program === "volume";
  const sceneValues = volume ? volumeScene(eye, aspect, seconds) : surfaceScene(eye, aspect);
  const scene = gpu.buffers.get("scene");
  if (scene && state.scene) {
    const data = new DataView(scene.bytes);
    for (const field of state.scene.fields) {
      const value = sceneValues[field.name];
      if (value !== undefined) packField(data, field, typeof value === "number" ? value : Array.from(value));
    }
    gpu.device.queue.writeBuffer(scene.buffer, 0, scene.bytes);
  }
  const page = {
    time: seconds,
    pickedCell: state.picked.cell,
    pickedPoint: state.picked.point,
    pickedPosition: state.picked.position,
  };
  let instances = 1;
  for (const block of state.blocks) {
    const uniform = gpu.buffers.get(block.name);
    if (!uniform) continue;
    const data = new DataView(uniform.bytes);
    for (const field of block.fields) {
      const value = pageParameter(field) ? page[shortName(field)] : state.values[field.name];
      if (value !== undefined) packField(data, field, value);
      if (isInstances(field)) instances = Math.min(64, Math.max(1, Math.round(value) || 1));
    }
    gpu.device.queue.writeBuffer(uniform.buffer, 0, uniform.bytes);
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
      ...(volume ? [] : [{ view: gpu.ids.createView(), clearValue: [0, 0, 0, 0], loadOp: "clear", storeOp: "store" }]),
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
  if (volume) {
    pass.draw(3);
  } else {
    pass.setVertexBuffer(0, gpu.mesh.vertices);
    pass.setIndexBuffer(gpu.mesh.indices, "uint32");
    pass.drawIndexed(gpu.mesh.count, instances);
  }
  pass.end();
  const at = pickPixel(volume);
  if (at) encoder.copyTextureToBuffer({ texture: gpu.ids, origin: at }, { buffer: gpu.pick.buffer }, [1, 1]);
  gpu.device.queue.submit([encoder.finish()]);
  if (at) readPick(gpu.mesh);
}

// ---------------------------------------------------------------------------------------------
// Picking: the ids the surface program wrote at the pointer's pixel, read back from the GPU. They
// are of what was drawn, so they are right for a surface a module moved or cut.

const picks = () => state.blocks.some((block) => block.fields.some((f) => /^picked/.test(shortName(f)) && pageParameter(f)));

// The pixel to read, or null when there is nothing to pick or the last read has not come back.
function pickPixel(volume) {
  if (volume || !state.pointer || !picks()) {
    setPicked(0, 0);
    return null;
  }
  if (gpu.pick.busy) return null;
  const box = gpu.canvas.getBoundingClientRect();
  const x = Math.floor(((state.pointer.x - box.left) / box.width) * gpu.canvas.width);
  const y = Math.floor(((state.pointer.y - box.top) / box.height) * gpu.canvas.height);
  return x >= 0 && y >= 0 && x < gpu.canvas.width && y < gpu.canvas.height ? [x, y] : null;
}

async function readPick(mesh) {
  const { buffer } = gpu.pick;
  gpu.pick.busy = true;
  try {
    await buffer.mapAsync(GPUMapMode.READ, 0, 16);
    const [cell, point] = new Uint32Array(buffer.getMappedRange(0, 16));
    buffer.unmap();
    // Ids of a mesh that has been replaced since mean nothing.
    if (state.pointer && mesh === gpu.mesh) setPicked(cell, point);
  } finally {
    gpu.pick.busy = false;
  }
}

function setPicked(cell, point) {
  const position = gpu.mesh.points[point - 1]?.position ?? [0, 0, 0];
  state.picked = { cell, point, position };
  const readout = $("picked");
  readout.hidden = !picks();
  const text = cell
    ? `Cell ${cell - 1} · point ${point - 1} at (${position.map((x) => x.toFixed(2)).join(", ")})`
    : "Point at the surface to pick";
  if (readout.textContent !== text) readout.textContent = text;
}

const fieldOfView = 0.75;

function surfaceScene(eye, aspect) {
  const view = lookAt(eye, [0, 0, 0], [0, 1, 0]);
  const modelToView = multiply(view, rotationY(state.spin));
  return {
    modelToClip: multiply(perspective(fieldOfView, aspect, 0.1, 20), modelToView),
    modelToView,
    lightDirection: [0.45, 0.65, 0.62, 0],
    baseColor: [0.78, 0.78, 0.8, 1],
    specular: [0.45, 0.45, 0.45, 40],
    viewport: [gpu.canvas.width, gpu.canvas.height],
  };
}

// The volume program builds its rays from the camera's axes, with right and up scaled to the
// edges of the view. Spinning moves the light around the cloud instead of turning the cloud, so
// the angle between the light and the eye, which is what a phase function answers to, keeps
// changing.
function volumeScene(eye, aspect, seconds) {
  const length = Math.hypot(...eye);
  const forward = eye.map((x) => -x / length);
  const flat = Math.hypot(forward[2], forward[0]);
  const right = [-forward[2] / flat, 0, forward[0] / flat];
  const up = [
    right[1] * forward[2] - right[2] * forward[1],
    right[2] * forward[0] - right[0] * forward[2],
    right[0] * forward[1] - right[1] * forward[0],
  ];
  const edge = Math.tan(fieldOfView / 2);
  const around = state.spin + 0.9;
  const height = 0.2;
  return {
    eye: [...eye, 1],
    right: [...right.map((x) => x * edge * aspect), 0],
    up: [...up.map((x) => x * edge), 0],
    forward: [...forward, 0],
    lightDirection: [Math.cos(height) * Math.sin(around), Math.sin(height), Math.cos(height) * Math.cos(around), 0],
    viewport: [gpu.canvas.width, gpu.canvas.height],
    extinction: 9,
    anisotropy: state.anisotropy,
    dataset: ["cloud", "phantom", "echo"].indexOf(state.dataset),
    time: seconds,
  };
}

function setGeometry(geometry) {
  $("geometry").value = geometry;
  if (geometry === state.geometry) return;
  state.geometry = geometry;
  uploadGeometry();
}

function setDataset(dataset) {
  state.dataset = dataset;
  $("dataset").value = dataset;
  showOptions();
}

// The view options of the renderer in use, and of its dataset where an option is for one only.
function showOptions() {
  for (const option of document.querySelectorAll("[data-program]"))
    option.hidden =
      option.dataset.program !== state.program || (option.dataset.only && option.dataset.only !== state.dataset);
}

function backgroundColor() {
  const dark = document.documentElement.dataset.theme === "dark" ||
    (!document.documentElement.dataset.theme && matchMedia("(prefers-color-scheme: dark)").matches);
  return dark ? { r: 0.075, g: 0.08, b: 0.095, a: 1 } : { r: 0.93, g: 0.935, b: 0.945, a: 1 };
}

// ---------------------------------------------------------------------------------------------
// Controls generated from the parameter schema

const attribute = (field, name) => field.attributes.find((a) => a.name === name)?.arguments;
const shortName = (field) => field.name.slice(field.name.lastIndexOf(".") + 1);
const typeOf = (field) => (field.runs === 1 ? field.scalar + (field.width > 1 ? field.width : "") : "");
const pageParameter = (field) => {
  const parameter = pageParameters[shortName(field)];
  return parameter?.type === typeOf(field) ? parameter : null;
};
// How many instances of the mesh to draw.
const isInstances = (field) => shortName(field) === "instances" && typeOf(field) === "uint";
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

function buildControls(blocks) {
  const container = $("controls");
  container.replaceChildren();
  const fields = blocks.flatMap((block) => block.fields);
  if (!fields.length) {
    container.append(note("This module has no parameters. Add a field with [Range(0, 1)] to get a slider."));
    return;
  }
  for (const field of fields) {
    const label = attribute(field, "Label")?.[0] ?? shortName(field);
    const range = attribute(field, "Range")?.map(Number) ?? [0, 1];
    const row = document.createElement("div");
    row.className = "control";
    const name = document.createElement("label");
    name.textContent = label;
    const source = document.createElement("code");
    source.className = "control-source";
    const attributes = field.attributes.map((a) => `[${a.name}(${a.arguments.map((x) => (isNaN(x) ? `"${x}"` : x)).join(", ")})]`);
    source.textContent = `${attributes.join(" ")} ${field.type} ${shortName(field)}`.trim();

    if (pageParameter(field)) {
      row.append(name, source, note(pageParameter(field).about));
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
      if (attribute(field, "Range")) [number.min, number.max] = range;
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

// The struct that implements a hooks interface, and the program that interface belongs to. A
// module that implements neither stays with the program in use.
function hooksOf(source) {
  for (const [program, { hooks }] of Object.entries(programs)) {
    const type = source.match(new RegExp(`struct\\s+(\\w+)\\s*:\\s*[^{]*\\b${hooks}\\b`))?.[1];
    if (type) return { program, type };
  }
  return { program: state.program, type: null };
}

// The types a module gives for the surface program's other stages, by interface.
function stagesOf(source) {
  const types = {};
  for (const stage of stages) {
    const type = source.match(new RegExp(`struct\\s+(\\w+)\\s*:\\s*[^{]*\\b${stage}\\b`))?.[1];
    if (type) types[stage] = type;
  }
  return types;
}

function showProgram(program) {
  state.program = program;
  Object.assign(state, programs[program].view);
  $("out-program").textContent = state.hosts[program];
  showOptions();
  $("spin-label").textContent = program === "volume" ? "Orbit the light" : "Spin";
}

function requestCompile() {
  if (!worker) return;
  if (state.busy) {
    state.queued = true;
    return;
  }
  const source = $("source").value;
  const { program, type } = hooksOf(source);
  const replaced = program === "surface" ? stagesOf(source) : {};
  const specializations = program === "surface" ? { ILightingModel: state.lighting, ...replaced } : {};
  if (type) specializations[programs[program].hooks] = type;
  $("lighting").disabled = "ILightingModel" in replaced;
  state.busy = true;
  state.pending = { program, type: type ?? Object.values(replaced)[0] ?? null };
  setStatus("Compiling…", "busy");
  worker.postMessage({
    type: "compile",
    id: ++state.nextId,
    request: {
      source: state.hosts[program],
      entryPoints: ["vertexMain", "fragmentMain"],
      modules: type || Object.keys(replaced).length ? [source] : [],
      specializations,
      hostOwned: programs[program].hostOwned,
      label: "playground",
    },
  });
}

async function compiled(result) {
  state.busy = false;
  const { program, type } = state.pending;
  const { hooks, defaults } = programs[program];
  if (!result.ok) {
    showOutputs(result, `Slang reported an error. The view keeps the last program that compiled.`);
    setStatus(`Compile failed after ${result.milliseconds.toFixed(0)} ms`, "error");
    selectTab("messages");
  } else {
    let message = type ? "" : `No struct in the module implements ${hooks}, so the program uses ${defaults}.`;
    let usable = true;
    if (gpu) {
      const built = await buildPipeline(result, program);
      usable = built.ok;
      message = [message, built.message].filter(Boolean).join("\n\n");
    }
    if (usable) {
      if (program !== state.program) showProgram(program);
      state.result = result;
      state.scene = result.bindings.find((b) => b.name === "scene") ?? null;
      state.blocks = result.schema.blocks;
      buildControls(state.blocks);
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
  // A volume example names the dataset it is for; the rest use the cloud.
  setDataset(example.data ?? "cloud");
  // An example may ask for a shape; the rest get the one chosen on the page.
  setGeometry(example.shape ?? state.chosenGeometry);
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
  const point = (event) => (state.pointer = { x: event.clientX, y: event.clientY });
  canvas.addEventListener("pointerdown", (event) => {
    point(event);
    drag = { x: event.clientX, y: event.clientY };
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener("pointerleave", () => (state.pointer = null));
  canvas.addEventListener("pointermove", (event) => {
    point(event);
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
    state.chosenGeometry = event.target.value;
    setGeometry(state.chosenGeometry);
  });
  $("lighting").addEventListener("change", (event) => {
    state.lighting = event.target.value;
    requestCompile();
  });
  $("dataset").addEventListener("change", (event) => setDataset(event.target.value));
  $("anisotropy").addEventListener("input", (event) => {
    state.anisotropy = Number(event.target.value);
    $("anisotropy-value").textContent = format(state.anisotropy);
  });
  for (const tab of document.querySelectorAll("[role=tab]")) tab.addEventListener("click", () => selectTab(tab.dataset.tab));
}

async function main() {
  wireEditor();
  wireView();
  selectTab("wgsl");

  const [examples, ...hosts] = await Promise.all([
    fetch("examples/index.json").then((r) => r.json()),
    ...Object.values(programs).map(({ file }) => fetch(file).then((r) => r.text())),
  ]);
  Object.keys(programs).forEach((program, i) => (state.hosts[program] = hosts[i]));
  state.examples = examples;
  showProgram(state.program);

  const list = $("examples");
  const groups = new Map();
  for (const example of examples) {
    const name = example.group ?? "Examples";
    if (!groups.has(name)) {
      const group = document.createElement("div");
      group.className = "example-group";
      group.setAttribute("role", "group");
      const heading = document.createElement("h3");
      heading.textContent = name;
      heading.id = `examples-${name.toLowerCase().replace(/\W+/g, "-")}`;
      group.setAttribute("aria-labelledby", heading.id);
      const buttons = document.createElement("div");
      buttons.className = "example-buttons";
      group.append(heading, buttons);
      list.append(group);
      groups.set(name, buttons);
    }
    const button = document.createElement("button");
    button.type = "button";
    button.className = "example";
    button.dataset.file = example.file;
    button.innerHTML = `<span>${example.title}</span><small>${example.hook}</small>`;
    button.addEventListener("click", () => loadExample(example));
    groups.get(name).append(button);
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
