# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

cmake_minimum_required(VERSION 3.21)

project(SlangKitPackageTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(SlangKit 0.1 REQUIRED)

add_executable(SlangKitPackageTest Dim.cpp)
target_link_libraries(SlangKitPackageTest PRIVATE SlangKit::SlangKit)
if(EMSCRIPTEN)
  # The Slang compiler needs more than Emscripten's fixed 16 MB.
  target_link_options(SlangKitPackageTest PRIVATE -sALLOW_MEMORY_GROWTH=1)
endif()

enable_testing()
add_test(NAME SlangKitPackageTest COMMAND SlangKitPackageTest)
