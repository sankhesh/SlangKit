// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

// Runs the Slang compiler off the main thread, so typing and drawing stay smooth while a
// program compiles.

import createSlangKit from "./slangkit.mjs";

let compiler = null;

function failure(message) {
  return {
    ok: false,
    diagnostics: message,
    wgsl: "",
    bindings: [],
    schema: { blocks: [], resources: [] },
  };
}

self.onmessage = async ({ data }) => {
  if (data.type === "init") {
    try {
      const slangkit = await createSlangKit({ wasmBinary: data.wasm });
      compiler = new slangkit.Compiler();
      self.postMessage({
        type: "ready",
        version: slangkit.version(),
        slang: slangkit.slangVersion(),
      });
    } catch (error) {
      self.postMessage({ type: "failed", message: String(error) });
    }
    return;
  }

  if (data.type === "compile") {
    const start = performance.now();
    let result;
    try {
      result = compiler.compile(data.request);
    } catch (error) {
      result = failure(`The compiler stopped: ${error}`);
    }
    delete result.spirv;
    result.milliseconds = performance.now() - start;
    self.postMessage({ type: "compiled", id: data.id, result });
  }
};
