// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

export interface Attribute {
  name: string;
  arguments: string[];
}

/** One field of a uniform block, with the layout needed to pack it. */
export interface Field {
  name: string;
  type: string;
  scalar: "float" | "int" | "uint" | "unknown";
  width: number;
  runs: number;
  offset: number;
  size: number;
  stride: number;
  attributes: Attribute[];
}

export interface Binding {
  name: string;
  group: number;
  binding: number;
  kind: string;
  dimension: string;
  used: boolean;
  sizeBytes: number;
  fields: Field[];
}

export interface Block {
  name: string;
  group: number;
  binding: number;
  sizeBytes: number;
  fields: Field[];
}

export interface Resource {
  name: string;
  field: string;
  group: number;
  binding: number;
  kind: string;
  dimension: string;
}

/** The bindings a renderer fills for the user: uniform blocks and resources. */
export interface Schema {
  blocks: Block[];
  resources: Resource[];
}

export interface CompileRequest {
  /** The Slang program. */
  source: string;
  /** Entry points to compile. Empty compiles every entry point in the program. */
  entryPoints?: string[];
  /** Sources of user modules, such as an implementation of IShaderHooks. */
  modules?: string[];
  /** Interface name to implementing type, for example { IShaderHooks: "Dim" }. */
  specializations?: Record<string, string>;
  defines?: Record<string, string>;
  target?: "wgsl" | "spirv";
  /** Reflect the bindings. Defaults to true. */
  reflect?: boolean;
  /** Names of bindings the renderer fills itself; they stay out of the schema. */
  hostOwned?: string[];
  label?: string;
}

export interface CompileResult {
  ok: boolean;
  target: "wgsl" | "spirv";
  wgsl: string;
  spirv: Uint8Array;
  /** What Slang reported: errors when ok is false, warnings otherwise. */
  diagnostics: string;
  fromCache: boolean;
  bindings: Binding[];
  schema: Schema;
}

export interface PackResult {
  /** The block's bytes, ready for a uniform buffer. */
  bytes: Uint8Array;
  /** Values that were not written, and why. */
  problems: { name: string; status: string }[];
}

export declare class Compiler {
  constructor();
  compile(request: CompileRequest): CompileResult;
  /** Frees the compiler and every module it has loaded. */
  delete(): void;
}

export interface SlangKit {
  Compiler: typeof Compiler;
  version(): string;
  slangVersion(): string;
  /** Names of the shared modules built into SlangKit. */
  libraryModules(): string[];
  librarySource(name: string): string;
  /** Writes values into a block from the schema, by field name. */
  packBlock(block: Block, values: Record<string, number | number[]>): PackResult;
}

export default function createSlangKit(options?: {
  locateFile?: (path: string, prefix: string) => string;
}): Promise<SlangKit>;
