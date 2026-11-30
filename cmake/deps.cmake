# SPDX-License-Identifier: GPL-3.0-or-later
# Dependencies, pinned in cpmfile.json and fetched through cmake/cpmutil.
# A normal build needs none of them: what is derived from them (the Lisp of
# src/isa/spirv/gen, src/isa/x86/gen, src/isa/vk/gen, src/isa/rv64/gen, src/isa/mips/gen) is in the tree. LPS3_REGEN fetches the inputs so
# the generators and their regeneration tests can run.
include_guard(GLOBAL)
option(LPS3_REGEN "Fetch generator inputs (SPIR-V grammar, Intel SDM, Vulkan registry and profiles, riscv-opcodes, binutils) and test the generated Lisp" OFF)
if(LPS3_REGEN)
    if(NOT DEFINED CPM_SOURCE_CACHE AND DEFINED ENV{CPM_SOURCE_CACHE})
        set(CPM_SOURCE_CACHE "$ENV{CPM_SOURCE_CACHE}" CACHE PATH "Directory to download CPM dependencies")
    endif()
    list(APPEND CMAKE_MODULE_PATH "${PROJECT_SOURCE_DIR}/cmake/cpmutil")
    include(CPMUtil)
    AddJsonPackage(NAME spirv-headers DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(LPS3_SPIRV_GRAMMAR
        "${SPIRV-Headers_SOURCE_DIR}/include/spirv/unified1/spirv.core.grammar.json"
        CACHE INTERNAL "SPIR-V core grammar")
    message(STATUS "SPIR-V grammar: ${LPS3_SPIRV_GRAMMAR}")

    # The Intel SDM, Volume 2: a PDF, not a source tree. It lives in the package cache at
    # <cache>/<package>/<version>/<file of the url> (as ScarletNX keeps it), downloaded where it is missing and checked
    # against cpmfile.json's SHA-512; its SHA-256 goes into the headers of src/isa/x86/gen.
    file(READ "${PROJECT_SOURCE_DIR}/cpmfile.json" lps3_cpm_json)
    string(JSON lps3_sdm_url GET "${lps3_cpm_json}" intel-sdm-vol2 url)
    string(JSON lps3_sdm_version GET "${lps3_cpm_json}" intel-sdm-vol2 version)
    string(JSON lps3_sdm_package GET "${lps3_cpm_json}" intel-sdm-vol2 package)
    string(JSON lps3_sdm_hash GET "${lps3_cpm_json}" intel-sdm-vol2 hash)
    string(TOLOWER "${lps3_sdm_package}" lps3_sdm_package)
    get_filename_component(lps3_sdm_file "${lps3_sdm_url}" NAME)
    if(CPM_SOURCE_CACHE)
        set(lps3_sdm_cache "${CPM_SOURCE_CACHE}")
    else()
        set(lps3_sdm_cache "${PROJECT_SOURCE_DIR}/.cache/cpm")
    endif()
    set(lps3_sdm_pdf "${lps3_sdm_cache}/${lps3_sdm_package}/${lps3_sdm_version}/${lps3_sdm_file}")
    if(NOT EXISTS "${lps3_sdm_pdf}")
        cpm_download("${lps3_sdm_url}" "${lps3_sdm_pdf}" "${lps3_sdm_hash}")
    endif()
    file(SHA512 "${lps3_sdm_pdf}" lps3_sdm_got)
    if(NOT lps3_sdm_got STREQUAL lps3_sdm_hash)
        message(FATAL_ERROR "${lps3_sdm_pdf} is not the Intel SDM ${lps3_sdm_version} cpmfile.json pins (SHA-512 ${lps3_sdm_got})")
    endif()
    file(SHA256 "${lps3_sdm_pdf}" lps3_sdm_sha256)
    set(LPS3_SDM_PDF "${lps3_sdm_pdf}" CACHE INTERNAL "Intel SDM Vol. 2 PDF")
    set(LPS3_SDM_SHA256 "${lps3_sdm_sha256}" CACHE INTERNAL "its SHA-256")
    find_program(LPS3_PDFTOTEXT pdftotext REQUIRED)
    message(STATUS "Intel SDM: ${LPS3_SDM_PDF}")

    AddJsonPackage(NAME vulkan-headers DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(LPS3_VK_REGISTRY "${Vulkan-Headers_SOURCE_DIR}/registry/vk.xml" CACHE INTERNAL "Vulkan registry")
    set(LPS3_VK_INCLUDE "${Vulkan-Headers_SOURCE_DIR}/include" CACHE INTERNAL "Vulkan headers of the registry")
    message(STATUS "Vulkan registry: ${LPS3_VK_REGISTRY}")

    # the spec's required limits (src/isa/vk/gen/limits.lisp, tools/vkgen/limits.cmake)
    AddJsonPackage(NAME vulkan-profiles DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(LPS3_VK_MIN_PROFILE "${Vulkan-Profiles_SOURCE_DIR}/profiles/LunarG/VP_LUNARG_minimum_requirements.json"
        CACHE INTERNAL "the Vulkan spec's minimum requirements as a profile")
    message(STATUS "Vulkan minimum requirements: ${LPS3_VK_MIN_PROFILE}")

    # the RISC-V encodings (src/isa/rv64/gen, tools/rvgen)
    AddJsonPackage(NAME riscv-opcodes DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(LPS3_RISCV_OPCODES_DIR "${riscv-opcodes_SOURCE_DIR}" CACHE INTERNAL "riscv-opcodes")
    message(STATUS "riscv-opcodes: ${LPS3_RISCV_OPCODES_DIR}")

    # the MIPS encodings (src/isa/mips/gen, tools/mipsgen): GNU binutils' opcode table
    AddJsonPackage(NAME binutils DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(LPS3_MIPS_OPC "${binutils_SOURCE_DIR}/opcodes/mips-opc.c" CACHE INTERNAL "binutils' MIPS opcode table")
    message(STATUS "MIPS opcode table: ${LPS3_MIPS_OPC}")
endif()
