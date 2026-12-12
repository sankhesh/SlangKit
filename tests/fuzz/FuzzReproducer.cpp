// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

#include "SlangKitReproducer.h"

#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <string>

#ifdef _WIN32
#include <process.h>
#define getpid _getpid
#else
#include <unistd.h>
#endif

namespace
{

const std::filesystem::path& bundle()
{
  static const std::filesystem::path dir = []
  {
    std::filesystem::path d =
      std::filesystem::temp_directory_path() / ("slangkit-fuzz-" + std::to_string(getpid()));
    std::filesystem::create_directories(d);
    std::ofstream(d / "program.slang") << "void main() {}\n";
    return d;
  }();
  return dir;
}

}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
  {
    std::ofstream out(bundle() / "options.txt", std::ios::binary | std::ios::trunc);
    out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(size));
  }
  slangkit::Reproducer reproducer;
  std::string error;
  if (slangkit::readReproducer(bundle().string(), reproducer, error))
    slangkit::reproducerName(reproducer);
  return 0;
}
