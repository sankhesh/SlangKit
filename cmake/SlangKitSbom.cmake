# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

# Writes an SPDX 2.3 document describing SlangKit and the Slang it was built with, and sets
# SLANGKIT_SBOM_FILE to its path.

set(SLANGKIT_SBOM_FILE "${CMAKE_CURRENT_BINARY_DIR}/SlangKit.spdx.json")

set(_SBOM_COMMIT "")
find_package(Git QUIET)
if(Git_FOUND AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/.git")
  execute_process(
    COMMAND "${GIT_EXECUTABLE}" -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse HEAD
    OUTPUT_VARIABLE _SBOM_COMMIT
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET)
  if(NOT _SBOM_COMMIT MATCHES "^[0-9a-f]+$")
    set(_SBOM_COMMIT "")
  endif()
endif()

string(REGEX REPLACE "^https://github.com/" "" _SBOM_REPOSITORY "${PROJECT_HOMEPAGE_URL}")
if(_SBOM_COMMIT)
  set(_SBOM_DOWNLOAD "git+${PROJECT_HOMEPAGE_URL}.git@${_SBOM_COMMIT}")
  set(_SBOM_PURL "pkg:github/${_SBOM_REPOSITORY}@${_SBOM_COMMIT}")
else()
  set(_SBOM_DOWNLOAD "git+${PROJECT_HOMEPAGE_URL}.git")
  set(_SBOM_PURL "pkg:github/${_SBOM_REPOSITORY}@v${PROJECT_VERSION}")
endif()

set(_SBOM_SUPPLIER "Person: Sankhesh Jhaveri")

set(_SBOM_COPYRIGHT "NOASSERTION")
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/LICENSE" _SBOM_COPYRIGHT_LINES REGEX "^Copyright")
if(_SBOM_COPYRIGHT_LINES)
  list(GET _SBOM_COPYRIGHT_LINES 0 _SBOM_COPYRIGHT)
endif()

set(_SBOM_SLANG_PACKAGE "")
set(_SBOM_SLANG_RELATIONSHIP "")
set(_SBOM_SLANG_KEY "none")
if(SLANGKIT_SLANG_ENABLED)
  set(_SBOM_SLANG_VERSION "")
  get_target_property(_SBOM_SLANG_INCLUDES Slang::Slang INTERFACE_INCLUDE_DIRECTORIES)
  foreach(_dir IN LISTS _SBOM_SLANG_INCLUDES)
    if(NOT _SBOM_SLANG_VERSION AND EXISTS "${_dir}/slang-tag-version.h")
      file(STRINGS "${_dir}/slang-tag-version.h" _SBOM_TAG_LINE REGEX "SLANG_TAG_VERSION")
      if(_SBOM_TAG_LINE MATCHES "\"v?([^\"]+)\"")
        set(_SBOM_SLANG_VERSION "${CMAKE_MATCH_1}")
      endif()
    endif()
  endforeach()

  set(_SBOM_SLANG_VERSION_FIELD "")
  set(_SBOM_SLANG_REFS "")
  if(_SBOM_SLANG_VERSION)
    set(_SBOM_SLANG_VERSION_FIELD "\n      \"versionInfo\": \"${_SBOM_SLANG_VERSION}\",")
    set(_SBOM_SLANG_REFS ",
      \"externalRefs\": [
        {
          \"referenceCategory\": \"PACKAGE-MANAGER\",
          \"referenceType\": \"purl\",
          \"referenceLocator\": \"pkg:github/shader-slang/slang@v${_SBOM_SLANG_VERSION}\"
        }
      ]")
  endif()

  set(_SBOM_SLANG_DOWNLOAD "NOASSERTION")
  set(_SBOM_SLANG_CHECKSUM "")
  set(_SBOM_SLANG_COMMENT "Found on the build machine with find_package(Slang). Not installed with SlangKit.")
  set(_SBOM_SLANG_RELATIONSHIP_COMMENT "Linked dynamically.")
  if(DEFINED slang_dist_SOURCE_DIR)
    set(_SBOM_SLANG_COMMENT "Prebuilt release. Its runtime libraries are installed with SlangKit, under the license in share/SlangKit/licenses/Slang-LICENSE. The binaries statically include third-party components, such as glslang and SPIRV-Tools, that this document does not list.")
    set(_SBOM_SLANG_RELATIONSHIP_COMMENT "Linked dynamically. The Slang runtime libraries are installed next to SlangKit.")
    if(NOT FETCHCONTENT_SOURCE_DIR_SLANG_DIST AND SLANGKIT_SLANG_URL)
      set(_SBOM_SLANG_DOWNLOAD "${SLANGKIT_SLANG_URL}")
      set(_SBOM_SLANG_CHECKSUM ",
      \"checksums\": [
        {
          \"algorithm\": \"SHA256\",
          \"checksumValue\": \"${SLANGKIT_SLANG_SHA256}\"
        }
      ]")
    endif()
  endif()
  set(_SBOM_SLANG_KEY "${_SBOM_SLANG_VERSION}/${_SBOM_SLANG_DOWNLOAD}/${SLANGKIT_SLANG_SHA256}")

  set(_SBOM_SLANG_PACKAGE ",
    {
      \"SPDXID\": \"SPDXRef-Package-Slang\",
      \"name\": \"Slang\",${_SBOM_SLANG_VERSION_FIELD}
      \"supplier\": \"Organization: The Khronos Group\",
      \"downloadLocation\": \"${_SBOM_SLANG_DOWNLOAD}\",
      \"filesAnalyzed\": false,
      \"homepage\": \"https://shader-slang.org\",
      \"licenseConcluded\": \"NOASSERTION\",
      \"licenseDeclared\": \"Apache-2.0 WITH LLVM-exception\",
      \"copyrightText\": \"NOASSERTION\",
      \"comment\": \"${_SBOM_SLANG_COMMENT}\"${_SBOM_SLANG_CHECKSUM}${_SBOM_SLANG_REFS}
    }")
  set(_SBOM_SLANG_RELATIONSHIP ",
    {
      \"spdxElementId\": \"SPDXRef-Package-SlangKit\",
      \"relationshipType\": \"DEPENDS_ON\",
      \"relatedSpdxElement\": \"SPDXRef-Package-Slang\",
      \"comment\": \"${_SBOM_SLANG_RELATIONSHIP_COMMENT}\"
    }")
endif()

string(TIMESTAMP _SBOM_CREATED "%Y-%m-%dT%H:%M:%SZ" UTC)
string(UUID _SBOM_UUID
  NAMESPACE "6ba7b811-9dad-11d1-80b4-00c04fd430c8"
  NAME "${PROJECT_HOMEPAGE_URL}/${PROJECT_VERSION}/${_SBOM_COMMIT}/${CMAKE_SYSTEM_NAME}/${CMAKE_SYSTEM_PROCESSOR}/${_SBOM_SLANG_KEY}"
  TYPE SHA1)

file(CONFIGURE OUTPUT "${SLANGKIT_SBOM_FILE}" @ONLY NEWLINE_STYLE UNIX CONTENT [=[{
  "spdxVersion": "SPDX-2.3",
  "dataLicense": "CC0-1.0",
  "SPDXID": "SPDXRef-DOCUMENT",
  "name": "SlangKit-@PROJECT_VERSION@-@CMAKE_SYSTEM_NAME@-@CMAKE_SYSTEM_PROCESSOR@",
  "documentNamespace": "@PROJECT_HOMEPAGE_URL@/spdx/SlangKit-@PROJECT_VERSION@-@_SBOM_UUID@",
  "creationInfo": {
    "created": "@_SBOM_CREATED@",
    "creators": [
      "Tool: CMake-@CMAKE_VERSION@"
    ]
  },
  "documentDescribes": [
    "SPDXRef-Package-SlangKit"
  ],
  "packages": [
    {
      "SPDXID": "SPDXRef-Package-SlangKit",
      "name": "SlangKit",
      "versionInfo": "@PROJECT_VERSION@",
      "supplier": "@_SBOM_SUPPLIER@",
      "downloadLocation": "@_SBOM_DOWNLOAD@",
      "filesAnalyzed": false,
      "homepage": "@PROJECT_HOMEPAGE_URL@",
      "licenseConcluded": "BSD-3-Clause",
      "licenseDeclared": "BSD-3-Clause",
      "copyrightText": "@_SBOM_COPYRIGHT@",
      "externalRefs": [
        {
          "referenceCategory": "PACKAGE-MANAGER",
          "referenceType": "purl",
          "referenceLocator": "@_SBOM_PURL@"
        }
      ]
    }@_SBOM_SLANG_PACKAGE@
  ],
  "relationships": [
    {
      "spdxElementId": "SPDXRef-DOCUMENT",
      "relationshipType": "DESCRIBES",
      "relatedSpdxElement": "SPDXRef-Package-SlangKit"
    }@_SBOM_SLANG_RELATIONSHIP@
  ]
}
]=])
