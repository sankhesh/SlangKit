# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

cmake_minimum_required(VERSION 3.21)

project(SlangKitPackageTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(SlangKit 0.1 REQUIRED)

add_executable(SlangKitPackageTest Dim.cpp)
target_link_libraries(SlangKitPackageTest PRIVATE SlangKit::SlangKit)

enable_testing()
add_test(NAME SlangKitPackageTest COMMAND SlangKitPackageTest)
