# SPDX-License-Identifier: GPL-3.0-or-later
# Dependencies, pinned in cpmfile.json and fetched through cmake/cpmutil.
# A normal build needs none of them: what is derived from them (the Lisp of
# src/isa/spirv/gen, src/isa/x86/gen, src/isa/vk/gen, src/isa/rv64/gen, src/isa/mips/gen) is in the tree. XSPE_REGEN fetches the inputs so
# the generators and their regeneration tests can run.
include_guard(GLOBAL)
option(XSPE_REGEN "Fetch generator inputs (SPIR-V grammar, Intel SDM, Vulkan registry and profiles, riscv-opcodes, binutils) and test the generated Lisp" OFF)
if(XSPE_REGEN)
    if(NOT DEFINED CPM_SOURCE_CACHE AND DEFINED ENV{CPM_SOURCE_CACHE})
        set(CPM_SOURCE_CACHE "$ENV{CPM_SOURCE_CACHE}" CACHE PATH "Directory to download CPM dependencies")
    endif()
    list(APPEND CMAKE_MODULE_PATH "${PROJECT_SOURCE_DIR}/cmake/cpmutil")
    include(CPMUtil)
    AddJsonPackage(NAME spirv-headers DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_SPIRV_GRAMMAR
        "${SPIRV-Headers_SOURCE_DIR}/include/spirv/unified1/spirv.core.grammar.json"
        CACHE INTERNAL "SPIR-V core grammar")
    message(STATUS "SPIR-V grammar: ${XSPE_SPIRV_GRAMMAR}")

    # The Intel SDM, Volume 2: a PDF, not a source tree. It lives in the package cache at
    # <cache>/<package>/<version>/<file of the url> (as ScarletNX keeps it), downloaded where it is missing and checked
    # against cpmfile.json's SHA-512; its SHA-256 goes into the headers of src/isa/x86/gen.
    file(READ "${PROJECT_SOURCE_DIR}/cpmfile.json" xspe_cpm_json)
    string(JSON xspe_sdm_url GET "${xspe_cpm_json}" intel-sdm-vol2 url)
    string(JSON xspe_sdm_version GET "${xspe_cpm_json}" intel-sdm-vol2 version)
    string(JSON xspe_sdm_package GET "${xspe_cpm_json}" intel-sdm-vol2 package)
    string(JSON xspe_sdm_hash GET "${xspe_cpm_json}" intel-sdm-vol2 hash)
    string(TOLOWER "${xspe_sdm_package}" xspe_sdm_package)
    get_filename_component(xspe_sdm_file "${xspe_sdm_url}" NAME)
    if(CPM_SOURCE_CACHE)
        set(xspe_sdm_cache "${CPM_SOURCE_CACHE}")
    else()
        set(xspe_sdm_cache "${PROJECT_SOURCE_DIR}/.cache/cpm")
    endif()
    set(xspe_sdm_pdf "${xspe_sdm_cache}/${xspe_sdm_package}/${xspe_sdm_version}/${xspe_sdm_file}")
    if(NOT EXISTS "${xspe_sdm_pdf}")
        cpm_download("${xspe_sdm_url}" "${xspe_sdm_pdf}" "${xspe_sdm_hash}")
    endif()
    file(SHA512 "${xspe_sdm_pdf}" xspe_sdm_got)
    if(NOT xspe_sdm_got STREQUAL xspe_sdm_hash)
        message(FATAL_ERROR "${xspe_sdm_pdf} is not the Intel SDM ${xspe_sdm_version} cpmfile.json pins (SHA-512 ${xspe_sdm_got})")
    endif()
    file(SHA256 "${xspe_sdm_pdf}" xspe_sdm_sha256)
    set(XSPE_SDM_PDF "${xspe_sdm_pdf}" CACHE INTERNAL "Intel SDM Vol. 2 PDF")
    set(XSPE_SDM_SHA256 "${xspe_sdm_sha256}" CACHE INTERNAL "its SHA-256")
    find_program(XSPE_PDFTOTEXT pdftotext REQUIRED)
    message(STATUS "Intel SDM: ${XSPE_SDM_PDF}")

    AddJsonPackage(NAME vulkan-headers DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_VK_REGISTRY "${Vulkan-Headers_SOURCE_DIR}/registry/vk.xml" CACHE INTERNAL "Vulkan registry")
    set(XSPE_VK_INCLUDE "${Vulkan-Headers_SOURCE_DIR}/include" CACHE INTERNAL "Vulkan headers of the registry")
    message(STATUS "Vulkan registry: ${XSPE_VK_REGISTRY}")

    # the spec's required limits (src/isa/vk/gen/limits.lisp, tools/vkgen/limits.cmake)
    AddJsonPackage(NAME vulkan-profiles DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_VK_MIN_PROFILE "${Vulkan-Profiles_SOURCE_DIR}/profiles/LunarG/VP_LUNARG_minimum_requirements.json"
        CACHE INTERNAL "the Vulkan spec's minimum requirements as a profile")
    message(STATUS "Vulkan minimum requirements: ${XSPE_VK_MIN_PROFILE}")

    # the RISC-V encodings (src/isa/rv64/gen, tools/rvgen)
    AddJsonPackage(NAME riscv-opcodes DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_RISCV_OPCODES_DIR "${riscv-opcodes_SOURCE_DIR}" CACHE INTERNAL "riscv-opcodes")
    message(STATUS "riscv-opcodes: ${XSPE_RISCV_OPCODES_DIR}")

    # the MIPS encodings (src/isa/mips/gen, tools/mipsgen): GNU binutils' opcode table
    AddJsonPackage(NAME binutils DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_MIPS_OPC "${binutils_SOURCE_DIR}/opcodes/mips-opc.c" CACHE INTERNAL "binutils' MIPS opcode table")
    message(STATUS "MIPS opcode table: ${XSPE_MIPS_OPC}")
endif()
