# Copyright 2026 Kitware, Inc.
# SPDX-License-Identifier: BSD-3-Clause

# Compiles every example on the playground page against the page's program for the hooks it
# implements, and checks that each preset value in site/examples/index.json names a parameter the
# example declares.

string(REPLACE "|" ";" _tool "${EMULATOR}")
list(APPEND _tool "${TOOL}")
file(MAKE_DIRECTORY "${WORK}")

file(READ "${SITE}/examples/index.json" _index)
string(JSON _count LENGTH "${_index}")
math(EXPR _last "${_count} - 1")
set(_problems "")
foreach(_i RANGE ${_last})
  string(JSON _file GET "${_index}" ${_i} file)
  file(STRINGS "${SITE}/examples/${_file}" _declaration
    REGEX "struct [A-Za-z0-9_]+ *: *I(Volume)?ShaderHooks")
  if(NOT _declaration MATCHES "struct ([A-Za-z0-9_]+) *: *(I[A-Za-z]+)")
    string(APPEND _problems "${_file}: no struct implements IShaderHooks or IVolumeShaderHooks\n")
    continue()
  endif()
  set(_type "${CMAKE_MATCH_1}")
  set(_hooks "${CMAKE_MATCH_2}")
  set(_program host.slang)
  if(_hooks STREQUAL "IVolumeShaderHooks")
    set(_program volume.slang)
  endif()
  # The surface program's other stages, which a module may replace as well.
  set(_stages "")
  foreach(_stage IMaterial ILightingModel INormalModifier ISurfaceOutput IVertexModifier)
    file(STRINGS "${SITE}/examples/${_file}" _declaration
      REGEX "struct [A-Za-z0-9_]+ *: *${_stage}")
    if(_declaration MATCHES "struct ([A-Za-z0-9_]+) *: *${_stage}")
      list(APPEND _stages -s "${_stage}=${CMAKE_MATCH_1}")
    endif()
  endforeach()
  execute_process(
    COMMAND ${_tool} "${SITE}/${_program}" -e vertexMain -e fragmentMain
      -m "${SITE}/examples/${_file}" -s ${_hooks}=${_type} ${_stages} --schema -
      -o "${WORK}/${_file}.wgsl"
    RESULT_VARIABLE _result OUTPUT_VARIABLE _schema ERROR_VARIABLE _error)
  if(NOT _result EQUAL 0)
    string(APPEND _problems "${_file}: exit ${_result}\n${_error}\n")
    continue()
  endif()
  string(JSON _values GET "${_index}" ${_i} values)
  string(JSON _names LENGTH "${_values}")
  if(_names GREATER 0)
    math(EXPR _lastName "${_names} - 1")
    foreach(_k RANGE ${_lastName})
      string(JSON _name MEMBER "${_values}" ${_k})
      string(FIND "${_schema}" "\"name\": \"${_name}\"" _at)
      if(_at EQUAL -1)
        string(APPEND _problems "${_file}: ${_name} is not a parameter\n")
      endif()
    endforeach()
  endif()
endforeach()

if(_problems)
  message(FATAL_ERROR "${_problems}")
endif()
