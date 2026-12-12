# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

add_executable(SlangKitJS SlangKitJS.cpp)
set_target_properties(SlangKitJS PROPERTIES OUTPUT_NAME slangkit SUFFIX ".mjs")
target_link_libraries(SlangKitJS PRIVATE SlangKit::SlangKit)
target_compile_options(SlangKitJS PRIVATE -fwasm-exceptions)
target_link_options(SlangKitJS PRIVATE
  -lembind
  -sMODULARIZE=1
  -sEXPORT_ES6=1
  -sEXPORT_NAME=createSlangKit
  -sENVIRONMENT=web,worker,node
  -sALLOW_MEMORY_GROWTH=1)

install(FILES
  "$<TARGET_FILE:SlangKitJS>"
  "$<TARGET_FILE_DIR:SlangKitJS>/slangkit.wasm"
  slangkit.d.ts
  DESTINATION ${CMAKE_INSTALL_DATADIR}/SlangKit/js)
