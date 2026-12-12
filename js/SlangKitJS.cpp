// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

#include "SlangKit.h"
#include "SlangKitVersion.h"

#include <emscripten/bind.h>
#include <emscripten/val.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

using emscripten::val;

namespace
{

bool has(const val& object, const char* key)
{
  return !object[key].isUndefined() && !object[key].isNull();
}

std::string text(const val& object, const char* key, const std::string& fallback = {})
{
  return has(object, key) ? object[key].as<std::string>() : fallback;
}

std::vector<std::string> strings(const val& object, const char* key)
{
  return has(object, key) ? emscripten::vecFromJSArray<std::string>(object[key])
                          : std::vector<std::string>();
}

std::vector<std::pair<std::string, std::string>> pairs(const val& object, const char* key)
{
  std::vector<std::pair<std::string, std::string>> result;
  if (!has(object, key))
    return result;
  const val entries = val::global("Object").call<val>("entries", object[key]);
  const unsigned count = entries["length"].as<unsigned>();
  for (unsigned i = 0; i < count; ++i)
    result.emplace_back(
      entries[i][0].as<std::string>(), val::global("String")(entries[i][1]).as<std::string>());
  return result;
}

val parse(const std::string& json)
{
  return val::global("JSON").call<val>("parse", json);
}

val bytes(const void* data, size_t size)
{
  return val::global("Uint8Array")
    .new_(emscripten::typed_memory_view(size, static_cast<const uint8_t*>(data)));
}

slangkit::ScalarType scalarType(const std::string& name)
{
  if (name == "float")
    return slangkit::ScalarType::Float32;
  if (name == "int")
    return slangkit::ScalarType::Int32;
  if (name == "uint")
    return slangkit::ScalarType::UInt32;
  return slangkit::ScalarType::Unknown;
}

const char* statusName(slangkit::PackStatus status)
{
  switch (status)
  {
    case slangkit::PackStatus::Packed:
      return "packed";
    case slangkit::PackStatus::NoField:
      return "no-field";
    case slangkit::PackStatus::Unsupported:
      return "unsupported";
    case slangkit::PackStatus::ScalarMismatch:
      return "scalar-mismatch";
    case slangkit::PackStatus::ShapeMismatch:
      return "shape-mismatch";
  }
  return "unsupported";
}

class Compiler
{
public:
  val compile(val request)
  {
    slangkit::CompileOptions options;
    const std::string target = text(request, "target", "wgsl");
    if (target != "wgsl" && target != "spirv")
    {
      val result = val::object();
      result.set("ok", false);
      result.set("diagnostics", "target must be \"wgsl\" or \"spirv\"");
      return result;
    }
    options.target = target == "spirv" ? slangkit::Target::SPIRV : slangkit::Target::WGSL;
    options.reflect = !has(request, "reflect") || request["reflect"].as<bool>();
    options.modules = strings(request, "modules");
    options.specializations = pairs(request, "specializations");
    options.defines = pairs(request, "defines");
    options.label = text(request, "label");

    const slangkit::Artifact artifact =
      m_compiler.compileSource(text(request, "source"), strings(request, "entryPoints"), options);

    val result = val::object();
    result.set("ok", static_cast<bool>(artifact));
    result.set("target", target);
    result.set("diagnostics", artifact.diagnostics);
    result.set("fromCache", artifact.fromCache);
    result.set("wgsl", artifact.wgsl);
    result.set("spirv", bytes(artifact.spirv.data(), artifact.spirv.size() * sizeof(uint32_t)));
    result.set("bindings", parse(slangkit::reflectionJson(artifact))["bindings"]);

    const std::vector<std::string> hostOwned = strings(request, "hostOwned");
    const slangkit::BindingPlan plan =
      slangkit::planBindings(artifact, [&hostOwned](const slangkit::ReflectedBinding& binding)
        { return std::find(hostOwned.begin(), hostOwned.end(), binding.name) != hostOwned.end(); });
    result.set("schema", parse(slangkit::parameterSchema(plan)));
    return result;
  }

private:
  slangkit::Compiler m_compiler;
};

val packBlock(val block, val values)
{
  std::vector<uint8_t> data(block["sizeBytes"].as<unsigned>(), 0);
  val problems = val::array();
  const val fields = block["fields"];
  const unsigned fieldCount = fields["length"].as<unsigned>();
  const val entries = val::global("Object").call<val>("entries", values);
  const unsigned count = entries["length"].as<unsigned>();
  for (unsigned i = 0; i < count; ++i)
  {
    const std::string name = entries[i][0].as<std::string>();
    slangkit::PackStatus status = slangkit::PackStatus::NoField;
    for (unsigned j = 0; j < fieldCount; ++j)
    {
      const val f = fields[j];
      if (f["name"].as<std::string>() != name)
        continue;
      slangkit::UniformField field;
      field.name = name;
      field.offset = f["offset"].as<unsigned>();
      field.size = f["size"].as<unsigned>();
      field.stride = f["stride"].as<unsigned>();
      field.width = f["width"].as<unsigned>();
      field.runs = f["runs"].as<unsigned>();
      field.scalar = scalarType(f["scalar"].as<std::string>());

      const val value = entries[i][1];
      const std::vector<double> numbers = value.isArray()
        ? emscripten::vecFromJSArray<double>(value)
        : std::vector<double>{ value.as<double>() };
      std::vector<uint32_t> words(numbers.size());
      for (size_t k = 0; k < numbers.size(); ++k)
      {
        if (field.scalar == slangkit::ScalarType::Float32)
        {
          const float v = static_cast<float>(numbers[k]);
          std::memcpy(&words[k], &v, sizeof v);
        }
        else if (field.scalar == slangkit::ScalarType::Int32)
        {
          words[k] = static_cast<uint32_t>(static_cast<int32_t>(numbers[k]));
        }
        else
        {
          words[k] = static_cast<uint32_t>(numbers[k]);
        }
      }

      slangkit::HostValue host;
      host.scalar = field.scalar;
      host.data = words.data();
      const uint32_t length = static_cast<uint32_t>(words.size());
      if (field.width != 0 && length > field.width && length % field.width == 0)
      {
        host.width = field.width;
        host.runs = length / field.width;
      }
      else
      {
        host.width = length;
        host.runs = 1;
      }
      status =
        words.empty() ? slangkit::PackStatus::ShapeMismatch : slangkit::pack(field, host, data);
      break;
    }
    if (status != slangkit::PackStatus::Packed)
    {
      val problem = val::object();
      problem.set("name", name);
      problem.set("status", std::string(statusName(status)));
      problems.call<void>("push", problem);
    }
  }

  val result = val::object();
  result.set("bytes", bytes(data.data(), data.size()));
  result.set("problems", problems);
  return result;
}

val libraryModules()
{
  return val::array(slangkit::Compiler::libraryModules());
}

std::string version()
{
  return SLANGKIT_VERSION_STRING;
}

}

EMSCRIPTEN_BINDINGS(slangkit)
{
  emscripten::function("version", &version);
  emscripten::function("slangVersion", &slangkit::Compiler::slangVersion);
  emscripten::function("libraryModules", &libraryModules);
  emscripten::function("librarySource", &slangkit::Compiler::librarySource);
  emscripten::function("packBlock", &packBlock);
  emscripten::class_<Compiler>("Compiler").constructor<>().function("compile", &Compiler::compile);
}
