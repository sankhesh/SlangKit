# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

set(SLANGKIT_FUZZ_SECONDS 30 CACHE STRING "How long each fuzzer runs as a test")

function(slangkit_fuzzer name)
  add_executable(${name} ${name}.cpp)
  target_link_libraries(${name} PRIVATE SlangKit::SlangKit)
  target_link_options(${name} PRIVATE -fsanitize=fuzzer)
  file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/${name}-corpus")
  add_test(NAME SlangKit.Fuzz.${name}
    COMMAND ${name} -max_total_time=${SLANGKIT_FUZZ_SECONDS} -max_len=4096
      "${CMAKE_CURRENT_BINARY_DIR}/${name}-corpus")
endfunction()

slangkit_fuzzer(FuzzReproducer)
if(SLANGKIT_SLANG_ENABLED)
  slangkit_fuzzer(FuzzCache)
endif()
