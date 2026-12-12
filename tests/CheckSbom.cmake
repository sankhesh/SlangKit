# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

file(READ "${SBOM}" _json)

function(expect path expected)
  string(JSON _value GET "${_json}" ${path})
  if(NOT _value STREQUAL expected)
    string(REPLACE ";" "." _where "${path}")
    message(FATAL_ERROR "${SBOM}: ${_where} is '${_value}', expected '${expected}'")
  endif()
endfunction()

expect("spdxVersion" "SPDX-2.3")
expect("dataLicense" "CC0-1.0")
expect("packages;0;name" "SlangKit")
expect("packages;0;versionInfo" "${VERSION}")
expect("packages;0;licenseDeclared" "BSD-3-Clause")
expect("relationships;0;relationshipType" "DESCRIBES")

string(JSON _created GET "${_json}" creationInfo created)
if(NOT _created MATCHES "^[0-9]+-[0-9]+-[0-9]+T[0-9]+:[0-9]+:[0-9]+Z$")
  message(FATAL_ERROR "${SBOM}: creationInfo.created is '${_created}'")
endif()

string(JSON _packages LENGTH "${_json}" packages)
string(JSON _relationships LENGTH "${_json}" relationships)
if(SLANG)
  if(NOT _packages EQUAL 2 OR NOT _relationships EQUAL 2)
    message(FATAL_ERROR "${SBOM}: a build with Slang must list Slang and depend on it")
  endif()
  expect("packages;1;name" "Slang")
  expect("relationships;1;relationshipType" "DEPENDS_ON")
  expect("relationships;1;relatedSpdxElement" "SPDXRef-Package-Slang")
elseif(NOT _packages EQUAL 1 OR NOT _relationships EQUAL 1)
  message(FATAL_ERROR "${SBOM}: a build without Slang must list only SlangKit")
endif()
