// Copyright 2026 Kitware, Inc.
// SPDX-License-Identifier: BSD-3-Clause

// Slang's WebAssembly libraries call _Unwind_CallPersonality from their landing pads. Emscripten
// 6.0.6 merged it into the personality function, which takes the same argument.
extern "C" int __gxx_wasm_personality_v0(void* exception);

extern "C" int _Unwind_CallPersonality(void* exception)
{
  return __gxx_wasm_personality_v0(exception);
}
