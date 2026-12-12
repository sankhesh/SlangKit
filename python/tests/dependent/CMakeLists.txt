# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

# A shared library laid out the way another wheel would ship one: installed in its own package
# next to the slangkit package, and finding SlangKit there instead of carrying a copy.

cmake_minimum_required(VERSION 3.21)

project(SlangKitDependent LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(SlangKit 0.1 REQUIRED)

add_library(dependent SHARED dependent.cpp)
target_link_libraries(dependent PRIVATE SlangKit::SlangKit)
if(APPLE)
  set_target_properties(dependent PROPERTIES INSTALL_RPATH "@loader_path/../slangkit/lib")
elseif(UNIX)
  set_target_properties(dependent PROPERTIES INSTALL_RPATH "$ORIGIN/../slangkit/lib")
endif()

install(TARGETS dependent LIBRARY DESTINATION . RUNTIME DESTINATION .)
