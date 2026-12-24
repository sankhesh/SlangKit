// Copyright 2026 Kitware, Inc.
// SPDX-License-Identifier: BSD-3-Clause

#pragma once

#include "SlangKitExport.h"

#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace slangkit
{

enum class Target
{
  WGSL,
  SPIRV,
};

enum class ArtifactSource
{
  None,
  Slang,
  Precompiled,
};

enum class BindingKind
{
  UniformBuffer,
  ReadOnlyStorageBuffer,
  StorageBuffer,
  SampledTexture,
  StorageTexture,
  Sampler,
  Other,
};

enum class TextureDimension
{
  None,
  D1,
  D2,
  D2Array,
  D3,
  Cube,
  CubeArray,
};

enum class ScalarType
{
  Unknown,
  Float32,
  Int32,
  UInt32,
};

enum class Stage : uint32_t
{
  Vertex = 1,
  Fragment = 2,
  Compute = 4,
};

struct UserAttribute
{
  std::string name;
  std::vector<std::string> arguments;
};

struct UniformField
{
  std::string name;
  uint64_t offset = 0;
  uint64_t size = 0;
  std::string type;
  ScalarType scalar = ScalarType::Unknown;
  uint32_t width = 0;
  uint32_t runs = 0;
  uint64_t count = 1;
  uint64_t stride = 0;
  bool columnMajor = false;
  std::vector<UserAttribute> attributes;
};

struct ReflectedBinding
{
  std::string name;
  uint32_t group = 0;
  uint32_t binding = 0;
  BindingKind kind = BindingKind::Other;
  bool used = true;
  uint32_t stages = 0;
  uint64_t sizeBytes = 0;
  TextureDimension viewDimension = TextureDimension::None;
  ScalarType sampleType = ScalarType::Unknown;
  bool multisampled = false;
  std::vector<UniformField> fields;
  std::vector<UserAttribute> attributes;
};

struct ReflectedConstant
{
  std::string name;
  uint32_t id = 0;
  ScalarType scalar = ScalarType::Unknown;
  bool isBool = false;
};

struct Artifact
{
  Target target = Target::WGSL;
  ArtifactSource source = ArtifactSource::None;
  std::string wgsl;
  std::vector<uint32_t> spirv;
  std::vector<ReflectedBinding> bindings;
  std::vector<ReflectedConstant> constants;
  std::string diagnostics;
  bool fromCache = false;

  explicit operator bool() const { return source != ArtifactSource::None; }
};

struct CompileOptions
{
  Target target = Target::WGSL;

  std::vector<std::pair<std::string, std::string>> defines;

  std::vector<std::string> searchPaths;

  bool reflect = false;

  std::vector<std::pair<std::string, std::string>> specializations;

  // Source text of modules that are all linked into the program.
  std::vector<std::string> modules;

  // Module name to source text. A module is compiled only when the program imports it, and wins
  // over a file of the same name in the search paths. Names are the imported module names, so
  // they never contain '-'. Each different set of sources starts a new Slang session, kept until
  // the Compiler is destroyed: keep the set the same between compiles when you can.
  std::map<std::string, std::string> moduleSources;

  std::string label;
};

struct Program
{
  std::string name;
  std::string source;
  std::vector<std::string> modules;
  std::vector<std::string> entryPoints;
  std::vector<Artifact> precompiled;
};

class SLANGKIT_EXPORT Compiler
{
public:
  Compiler();
  ~Compiler();

  Compiler(const Compiler&) = delete;
  Compiler& operator=(const Compiler&) = delete;
  Compiler(Compiler&&) noexcept;
  Compiler& operator=(Compiler&&) noexcept;

  static bool slangAvailable();
  static std::string slangVersion();

  static std::vector<std::string> libraryModules();
  static std::string librarySource(const std::string& name);
  static bool writeLibraryModules(const std::string& directory);

  Artifact compileSource(const std::string& source,
    const std::vector<std::string>& entryPoints = {}, const CompileOptions& options = {});

  Artifact compileProgram(const Program& program, const CompileOptions& options = {});

  void setCacheDirectory(const std::string& directory);

  void setDumpDirectory(const std::string& directory);

private:
  Artifact compileText(const std::string& source, const std::vector<std::string>& programModules,
    const std::vector<std::string>& entryPoints, const CompileOptions& options);

  struct SlangState;
  std::unique_ptr<SlangState> m_slang;
};

}
