// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

#include <cstddef>
#include <cstdint>
#include <string>

namespace slangkit
{
void fuzzCacheReader(const std::string& data);
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
  slangkit::fuzzCacheReader(std::string(reinterpret_cast<const char*>(data), size));
  return 0;
}
