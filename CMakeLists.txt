# Copyright 2026 Kitware, Inc.
# SPDX-License-Identifier: BSD-3-Clause

cmake_minimum_required(VERSION 3.21)

project(SlangKit
  VERSION 0.1.0
  DESCRIPTION "Typed shader customization for WebGPU renderers, built on Slang"
  HOMEPAGE_URL "https://github.com/sankhesh/SlangKit"
  LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
set(CMAKE_INSTALL_MESSAGE LAZY)

if(WIN32 AND PROJECT_IS_TOP_LEVEL AND NOT CMAKE_RUNTIME_OUTPUT_DIRECTORY)
  set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/bin")
endif()

# Bump when a released header changes the layout or signature of anything a consumer links against.
set(SLANGKIT_ABI_VERSION 0)

include(GNUInstallDirs)
include(CMakePackageConfigHelpers)
include(FetchContent)
include(CMakeDependentOption)

# Installed libraries find SlangKit and Slang next to them; skc finds them from bin/.
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path;@loader_path/../${CMAKE_INSTALL_LIBDIR}")
else()
  set(CMAKE_INSTALL_RPATH "$ORIGIN;$ORIGIN/../${CMAKE_INSTALL_LIBDIR}")
endif()

option(SLANGKIT_USE_SLANG "Enable Slang JIT compilation" ON)
option(SLANGKIT_BUILD_FUZZERS "Build the libFuzzer targets in tests/fuzz (needs Clang)" OFF)
if(SLANGKIT_BUILD_FUZZERS)
  if(NOT CMAKE_CXX_COMPILER_ID MATCHES "Clang")
    message(FATAL_ERROR "SLANGKIT_BUILD_FUZZERS needs Clang")
  endif()
  add_compile_definitions(SLANGKIT_FUZZING)
  add_compile_options(-fsanitize=fuzzer-no-link,address,undefined -fno-sanitize-recover=undefined
    -fno-omit-frame-pointer)
  add_link_options(-fsanitize=fuzzer-no-link,address,undefined)
endif()
set(SLANGKIT_SLANG_ENABLED FALSE)

if(SLANGKIT_USE_SLANG)
  find_package(Slang QUIET)

  if(NOT Slang_FOUND)
    set(_SLANG_VER "2026.13.1")
    set(_SLANG_SHA256_linux_aarch64   "d881149ae086a383ab7fe6f913fd7065fae2ef3e7394fbf309fa5a4405c79f7d")
    set(_SLANG_SHA256_linux_x86_64    "d6cd8e6b4c1347446762b9fe2a05badd47391742944d2ea63fd1d03cf3806ae4")
    set(_SLANG_SHA256_macos_aarch64   "8b659ea0882bba494c6ddd337f0bd532707f55157b8becabaea2ee15b195ff1a")
    set(_SLANG_SHA256_macos_x86_64    "cbbaec09d36126354e43330d240ac75009e2730462abbefab604d86d90d8f919")
    set(_SLANG_SHA256_windows_aarch64 "d34469404f092b8ac9fd6b11fb6e1bd653ab03b9a8e5cbfb694707b3f08e7f75")
    set(_SLANG_SHA256_windows_x86_64  "fa1c9bcab2cdcd3626f7a1e250dd35d606c1b84745b64627f1dd63fca3746a70")
    set(_SLANG_SHA256_wasm_libs       "4ed3d21d6c64900c51f2bfc4c419633786a66450401144e1741e1d91645b5171")
    set(_SLANG_SHA256_wasm64          "d705334cad036006ee73b7f78e941a00ce42b0ebdbf5e5b1c2400c7f07aea638")

    if(EMSCRIPTEN)
      set(_SLANG_OS "wasm")
    elseif(APPLE)
      set(_SLANG_OS "macos")
    elseif(WIN32)
      set(_SLANG_OS "windows")
    else()
      set(_SLANG_OS "linux")
    endif()
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64|ARM64)$")
      set(_SLANG_ARCH "aarch64")
    else()
      set(_SLANG_ARCH "x86_64")
    endif()
    set(_SLANG_RELEASE_URL "https://github.com/shader-slang/slang/releases/download/v${_SLANG_VER}")
    # Builds of the same Slang release that Slang does not publish, made by
    # tools/slang/build-slang.sh.
    set(_SLANGKIT_SLANG_RELEASE_URL
      "https://github.com/sankhesh/SlangKit/releases/download/slang-v${_SLANG_VER}")
    # Slang's glibc 2.28 builds also run on older distributions.
    set(_SLANG_VARIANT "")
    if(_SLANG_OS STREQUAL "linux")
      set(_SLANG_VARIANT "-glibc-2.28")
    elseif(_SLANG_OS STREQUAL "macos")
      # Slang's macOS builds require macOS 26. SlangKit's run on macOS 11.0 (arm64) and 10.15
      # (x86_64).
      set(_SLANG_VARIANT "-slangkit")
      set(_SLANG_RELEASE_URL "${_SLANGKIT_SLANG_RELEASE_URL}")
    endif()
    set(_SLANG_ARCHIVE "slang-${_SLANG_VER}-${_SLANG_OS}-${_SLANG_ARCH}${_SLANG_VARIANT}.zip")
    set(SLANGKIT_SLANG_SHA256 "${_SLANG_SHA256_${_SLANG_OS}_${_SLANG_ARCH}}")
    if(EMSCRIPTEN)
      set(_SLANG_ARCHIVE "slang-${_SLANG_VER}-wasm-libs.zip")
      set(SLANGKIT_SLANG_SHA256 "${_SLANG_SHA256_wasm_libs}")
      if(NOT FETCHCONTENT_SOURCE_DIR_SLANG_DIST)
        include(CheckCXXSourceCompiles)
        # The checks read predefined macros, so they compile without linking.
        set(_SLANG_TRY_COMPILE_TARGET_TYPE "${CMAKE_TRY_COMPILE_TARGET_TYPE}")
        set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
        check_cxx_source_compiles("
          #ifdef __EMSCRIPTEN_PTHREADS__
          #error
          #endif
          int main() { return 0; }" SLANGKIT_WASM_SINGLE_THREADED)
        if(NOT SLANGKIT_WASM_SINGLE_THREADED)
          message(FATAL_ERROR
            "Slang's WebAssembly libraries are single-threaded, and this build uses -pthread. "
            "Set FETCHCONTENT_SOURCE_DIR_SLANG_DIST to a Slang built with -pthread, or set "
            "SLANGKIT_USE_SLANG=OFF to use precompiled programs only.")
        endif()
        check_cxx_source_compiles("
          #ifndef __wasm64__
          #error
          #endif
          int main() { return 0; }" SLANGKIT_WASM64)
        set(CMAKE_TRY_COMPILE_TARGET_TYPE "${_SLANG_TRY_COMPILE_TARGET_TYPE}")
        # Slang's WebAssembly libraries are 32-bit. SlangKit's are built with -sMEMORY64.
        if(SLANGKIT_WASM64)
          set(_SLANG_ARCHIVE "slang-${_SLANG_VER}-wasm64-slangkit.zip")
          set(SLANGKIT_SLANG_SHA256 "${_SLANG_SHA256_wasm64}")
          set(_SLANG_RELEASE_URL "${_SLANGKIT_SLANG_RELEASE_URL}")
        endif()
      endif()
    endif()
    set(SLANGKIT_SLANG_VERSION "${_SLANG_VER}")
    set(SLANGKIT_SLANG_URL "${_SLANG_RELEASE_URL}/${_SLANG_ARCHIVE}")

    FetchContent_Declare(slang_dist
      URL "${SLANGKIT_SLANG_URL}"
      URL_HASH "SHA256=${SLANGKIT_SLANG_SHA256}"
      DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
    FetchContent_MakeAvailable(slang_dist)

    set(_SLANG_LICENSE "${slang_dist_SOURCE_DIR}/LICENSE")
    if(EMSCRIPTEN AND NOT EXISTS "${_SLANG_LICENSE}")
      # The WebAssembly archive holds no license, and the libraries are passed on.
      set(_SLANG_LICENSE "${CMAKE_CURRENT_BINARY_DIR}/Slang-LICENSE")
      file(DOWNLOAD "https://raw.githubusercontent.com/shader-slang/slang/v${_SLANG_VER}/LICENSE"
        "${_SLANG_LICENSE}"
        EXPECTED_HASH SHA256=b738d98b7725414b534c119ac66126876b8cbd40aa8ae48210db190714b81670)
    endif()

    set(_SLANG_INC "${slang_dist_SOURCE_DIR}/include")
    set(_SLANG_IMPLIB "")
    set(_SLANG_STATIC_LIBS "")
    if(EMSCRIPTEN)
      set(_SLANG_LIB "${slang_dist_SOURCE_DIR}/lib/libslang-compiler.a")
      set(_SLANG_STATIC_LIBS slang-compiler compiler-core core lz4 miniz cmark-gfm)
    elseif(APPLE)
      set(_SLANG_LIB "${slang_dist_SOURCE_DIR}/lib/libslang.dylib")
    elseif(WIN32)
      set(_SLANG_LIB "${slang_dist_SOURCE_DIR}/bin/slang.dll")
      set(_SLANG_IMPLIB "${slang_dist_SOURCE_DIR}/lib/slang.lib")
    else()
      set(_SLANG_LIB "${slang_dist_SOURCE_DIR}/lib/libslang.so")
    endif()

    if(_SLANG_STATIC_LIBS AND EXISTS "${_SLANG_LIB}" AND EXISTS "${_SLANG_INC}/slang.h")
      add_library(Slang::Slang INTERFACE IMPORTED GLOBAL)
      set_target_properties(Slang::Slang PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${_SLANG_INC}")
      set(Slang_FOUND TRUE)
    elseif(EXISTS "${_SLANG_LIB}" AND EXISTS "${_SLANG_INC}/slang.h")
      add_library(Slang::Slang SHARED IMPORTED GLOBAL)
      set_target_properties(Slang::Slang PROPERTIES
        IMPORTED_LOCATION             "${_SLANG_LIB}"
        INTERFACE_INCLUDE_DIRECTORIES "${_SLANG_INC}")
      if(_SLANG_IMPLIB)
        set_target_properties(Slang::Slang PROPERTIES IMPORTED_IMPLIB "${_SLANG_IMPLIB}")
      endif()
      set(Slang_FOUND TRUE)
    endif()
  endif()

  if(Slang_FOUND)
    set(SLANGKIT_SLANG_ENABLED TRUE)
    message(STATUS "SlangKit: Slang found — JIT compilation enabled (SPIR-V + WGSL output)")
  else()
    message(STATUS "SlangKit: Slang not found — only precompiled programs are available")
  endif()
else()
  message(STATUS "SlangKit: Slang disabled — only precompiled programs are available")
endif()

set(_PUBLIC_INCLUDE_DIR "${CMAKE_CURRENT_BINARY_DIR}/include")
configure_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake/SlangKitVersion.h.in"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitVersion.h"
  @ONLY)
foreach(_header IN ITEMS SlangKit.h SlangKitCompiler.h SlangKitParameters.h SlangKitReproducer.h
    SlangKitWebGPU.h)
  configure_file("${CMAKE_CURRENT_SOURCE_DIR}/${_header}" "${_PUBLIC_INCLUDE_DIR}/${_header}"
    COPYONLY)
endforeach()

set(_SHADER_DIR   "${CMAKE_CURRENT_SOURCE_DIR}/shaders")
set(_SOURCES_HDR  "${CMAKE_CURRENT_BINARY_DIR}/SlangKitSources.h")

set(_SLANG_FILES
  "${_SHADER_DIR}/slangkit_attributes.slang"
  "${_SHADER_DIR}/slangkit_core.slang"
  "${_SHADER_DIR}/slangkit_shading.slang"
  "${_SHADER_DIR}/slangkit_hooks.slang"
  "${_SHADER_DIR}/slangkit_surface.slang"
  "${_SHADER_DIR}/slangkit_volume.slang"
  "${_SHADER_DIR}/slangkit_intersect.slang")

# The module that tells a shader which SlangKit it is compiled with.
set(_VERSION_MODULE "${CMAKE_CURRENT_BINARY_DIR}/shaders/slangkit_version.slang")
configure_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake/slangkit_version.slang.in"
  "${_VERSION_MODULE}"
  @ONLY)

add_custom_command(
  OUTPUT  "${_SOURCES_HDR}"
  COMMAND "${CMAKE_COMMAND}"
    -DSHADER_DIR=${_SHADER_DIR}
    -DEXTRA_FILES=${_VERSION_MODULE}
    -DOUT_HEADER=${_SOURCES_HDR}
    -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/EmbedShaders.cmake"
  DEPENDS ${_SLANG_FILES}
          "${_VERSION_MODULE}"
          "${CMAKE_CURRENT_SOURCE_DIR}/cmake/EmbedShaders.cmake"
  COMMENT "Embedding Slang shader sources into SlangKitSources.h"
  VERBATIM)

add_custom_target(SlangKit_embed_shaders DEPENDS "${_SOURCES_HDR}")

# Emscripten has no shared libraries a renderer can link at build time.
set(_SLANGKIT_LIBRARY_TYPE SHARED)
if(EMSCRIPTEN)
  set(_SLANGKIT_LIBRARY_TYPE STATIC)
endif()

add_library(SlangKit ${_SLANGKIT_LIBRARY_TYPE}
  SlangKitCompiler.cpp
  SlangKitParameters.cpp
  SlangKitReproducer.cpp)

add_library(SlangKit::SlangKit ALIAS SlangKit)

set_target_properties(SlangKit PROPERTIES
  VERSION   ${PROJECT_VERSION}
  SOVERSION ${SLANGKIT_ABI_VERSION})

if(WIN32 AND SLANGKIT_SLANG_ENABLED AND DEFINED slang_dist_SOURCE_DIR)
  file(GLOB _SLANG_DLLS "${slang_dist_SOURCE_DIR}/bin/slang*.dll")
  list(FILTER _SLANG_DLLS EXCLUDE REGEX "slang-(llvm|rt)")
  add_custom_command(TARGET SlangKit POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different ${_SLANG_DLLS} "$<TARGET_FILE_DIR:SlangKit>"
    VERBATIM)
endif()

add_dependencies(SlangKit SlangKit_embed_shaders)

target_include_directories(SlangKit
  PUBLIC
    $<BUILD_INTERFACE:${_PUBLIC_INCLUDE_DIR}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}/SlangKit>
  PRIVATE
    "${CMAKE_CURRENT_BINARY_DIR}")

if(SLANGKIT_SLANG_ENABLED)
  target_compile_definitions(SlangKit PRIVATE SLANGKIT_USE_SLANG)
  if(_SLANG_STATIC_LIBS)
    # A static SlangKit passes Slang's static libraries on to whatever links it, so they are
    # exported and installed with it.
    add_library(SlangKit_slang INTERFACE)
    set_target_properties(SlangKit_slang PROPERTIES EXPORT_NAME slang)
    foreach(_lib IN LISTS _SLANG_STATIC_LIBS)
      target_link_libraries(SlangKit_slang INTERFACE
        "$<BUILD_INTERFACE:${slang_dist_SOURCE_DIR}/lib/lib${_lib}.a>"
        "$<INSTALL_INTERFACE:$<INSTALL_PREFIX>/${CMAKE_INSTALL_LIBDIR}/lib${_lib}.a>")
      install(FILES "${slang_dist_SOURCE_DIR}/lib/lib${_lib}.a" DESTINATION ${CMAKE_INSTALL_LIBDIR})
    endforeach()
    # Slang's libraries call a runtime function that Emscripten 6.0.6 removed.
    if(EMSCRIPTEN_VERSION VERSION_GREATER_EQUAL "6.0.6")
      target_sources(SlangKit PRIVATE SlangKitUnwind.cpp)
    endif()
    # Slang's libraries are built with WebAssembly exceptions, and a link cannot mix models.
    target_compile_options(SlangKit PRIVATE -fwasm-exceptions)
    target_link_options(SlangKit_slang INTERFACE -fwasm-exceptions)
    target_include_directories(SlangKit PRIVATE "${_SLANG_INC}")
    target_link_libraries(SlangKit PRIVATE SlangKit_slang)
    install(TARGETS SlangKit_slang EXPORT SlangKitTargets)
  else()
    target_link_libraries(SlangKit PRIVATE Slang::Slang)
  endif()
endif()

# On Emscripten skc and the tests run in node, on the host's files.
set(_SLANGKIT_NODE_LINK_OPTIONS "")
if(EMSCRIPTEN)
  set(_SLANGKIT_NODE_LINK_OPTIONS -sNODERAWFS=1 -sALLOW_MEMORY_GROWTH=1 -sSTACK_SIZE=1MB
    -sEXIT_RUNTIME=1)
endif()

include(GenerateExportHeader)
generate_export_header(SlangKit
  EXPORT_MACRO_NAME SLANGKIT_EXPORT
  EXPORT_FILE_NAME  "${_PUBLIC_INCLUDE_DIR}/SlangKitExport.h")

option(SLANGKIT_BUILD_TOOLS "Build the skc command line tool" ${PROJECT_IS_TOP_LEVEL})
if(SLANGKIT_SLANG_ENABLED AND SLANGKIT_BUILD_TOOLS)
  find_program(SLANGKIT_TINT_EXECUTABLE tint
    DOC "tint executable that skc uses by default to validate WGSL")
  set(_tint "")
  if(SLANGKIT_TINT_EXECUTABLE)
    set(_tint "${SLANGKIT_TINT_EXECUTABLE}")
  endif()
  add_executable(skc tools/skc.cpp)
  add_executable(SlangKit::skc ALIAS skc)
  target_link_libraries(skc PRIVATE SlangKit)
  target_link_options(skc PRIVATE ${_SLANGKIT_NODE_LINK_OPTIONS})
  target_compile_definitions(skc PRIVATE SLANGKIT_TINT_EXECUTABLE="${_tint}")
  # A WebAssembly skc runs in node and serves the tests; it is not a tool for the build machine.
  if(NOT EMSCRIPTEN)
    install(TARGETS skc EXPORT SlangKitTargets RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
  endif()
endif()

cmake_dependent_option(SLANGKIT_BUILD_JS
  "Build slangkit.mjs, a WebAssembly module with a JavaScript API" ${PROJECT_IS_TOP_LEVEL}
  "EMSCRIPTEN;SLANGKIT_SLANG_ENABLED" OFF)
if(SLANGKIT_BUILD_JS)
  add_subdirectory(js)
endif()

install(TARGETS SlangKit
  EXPORT  SlangKitTargets
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
  ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
  INCLUDES DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/SlangKit)

# A downloaded Slang is installed nowhere else, so install the parts of its runtime that SlangKit
# loads. slang-llvm and slang-rt only serve CPU targets. The unversioned names are symbolic links
# for linking against Slang directly, which a wheel would store as full copies.
if(SLANGKIT_SLANG_ENABLED AND DEFINED slang_dist_SOURCE_DIR)
  if(WIN32)
    install(DIRECTORY "${slang_dist_SOURCE_DIR}/bin/"
      DESTINATION ${CMAKE_INSTALL_BINDIR}
      FILES_MATCHING PATTERN "slang*.dll"
      PATTERN "slang-llvm*" EXCLUDE
      PATTERN "slang-rt*" EXCLUDE)
  elseif(NOT _SLANG_STATIC_LIBS)
    install(DIRECTORY "${slang_dist_SOURCE_DIR}/lib/"
      DESTINATION ${CMAKE_INSTALL_LIBDIR}
      FILES_MATCHING PATTERN "libslang*"
      PATTERN "libslang-llvm*" EXCLUDE
      PATTERN "libslang-rt*" EXCLUDE
      PATTERN "libslang${CMAKE_SHARED_LIBRARY_SUFFIX}" EXCLUDE
      PATTERN "libslang-compiler${CMAKE_SHARED_LIBRARY_SUFFIX}" EXCLUDE
      PATTERN "cmake" EXCLUDE
      PATTERN "pkgconfig" EXCLUDE
      PATTERN "slang-standard-module-*" EXCLUDE)
  endif()
  install(FILES "${_SLANG_LICENSE}"
    DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit/licenses
    RENAME Slang-LICENSE)
endif()

install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit/licenses RENAME SlangKit-LICENSE)

include(cmake/SlangKitSbom.cmake)
install(FILES "${SLANGKIT_SBOM_FILE}" DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit)

install(FILES
  "${_PUBLIC_INCLUDE_DIR}/SlangKit.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitCompiler.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitParameters.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitReproducer.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitWebGPU.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitVersion.h"
  "${_PUBLIC_INCLUDE_DIR}/SlangKitExport.h"
  DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/SlangKit)

install(DIRECTORY shaders/
  DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit/shaders
  FILES_MATCHING PATTERN "*.slang")
install(FILES "${_VERSION_MODULE}" DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit/shaders)

install(EXPORT SlangKitTargets
  FILE      SlangKitTargets.cmake
  NAMESPACE SlangKit::
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SlangKit)

export(EXPORT SlangKitTargets
  FILE      "${CMAKE_CURRENT_BINARY_DIR}/SlangKitTargets.cmake"
  NAMESPACE SlangKit::)

configure_package_config_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake/SlangKitConfig.cmake.in"
  "${CMAKE_CURRENT_BINARY_DIR}/SlangKitConfig.cmake"
  INSTALL_DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/SlangKit")

if(PROJECT_VERSION_MAJOR EQUAL 0)
  set(_SLANGKIT_COMPATIBILITY SameMinorVersion)
else()
  set(_SLANGKIT_COMPATIBILITY SameMajorVersion)
endif()
# Emscripten's toolchain file reads the pointer size from CMAKE_C_FLAGS only, so a 64-bit build of
# C++ alone looks like a 32-bit one. A 64-bit package leaves that check to the linker.
set(_SLANGKIT_ARCH_INDEPENDENT "")
if(EMSCRIPTEN AND CMAKE_CXX_FLAGS MATCHES "MEMORY64|-m64|--target=wasm64")
  set(_SLANGKIT_ARCH_INDEPENDENT ARCH_INDEPENDENT)
endif()
write_basic_package_version_file(
  "${CMAKE_CURRENT_BINARY_DIR}/SlangKitConfigVersion.cmake"
  VERSION ${PROJECT_VERSION}
  COMPATIBILITY ${_SLANGKIT_COMPATIBILITY}
  ${_SLANGKIT_ARCH_INDEPENDENT})

install(FILES
  "${CMAKE_CURRENT_BINARY_DIR}/SlangKitConfig.cmake"
  "${CMAKE_CURRENT_BINARY_DIR}/SlangKitConfigVersion.cmake"
  DESTINATION "${CMAKE_INSTALL_LIBDIR}/cmake/SlangKit")

option(SLANGKIT_BUILD_TESTING "Build SlangKit tests" ${PROJECT_IS_TOP_LEVEL})
if(SLANGKIT_BUILD_TESTING)
  enable_testing()
  add_subdirectory(tests)
  if(SLANGKIT_BUILD_FUZZERS)
    add_subdirectory(tests/fuzz)
  endif()
endif()
