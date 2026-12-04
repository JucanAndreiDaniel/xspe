# SPDX-License-Identifier: GPL-3.0-or-later
# Dependencies, pinned in cpmfile.json and fetched through cmake/cpmutil.
# A normal build needs none of them: what is derived from them (the Lisp of
# src/isa/spirv/gen, src/isa/x86/gen, src/isa/vk/gen, src/isa/rv64/gen, src/isa/mips/gen, src/isa/m68k/gen,
# src/isa/maxwell/gen) is in the tree. XSPE_REGEN fetches the inputs so
# the generators and their regeneration tests can run.
include_guard(GLOBAL)
option(XSPE_REGEN "Fetch generator inputs (SPIR-V grammar, Intel SDM, Vulkan registry and profiles, riscv-opcodes, open-gpu-doc, binutils) and test the generated Lisp" OFF)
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

    # AMD's Sea Islands (GCN gfx7) ISA guide: a PDF, kept as the SDM is (src/isa/gcn/gen, tools/gcngen)
    string(JSON xspe_gcn_url GET "${xspe_cpm_json}" amd-gcn-ci-isa url)
    string(JSON xspe_gcn_version GET "${xspe_cpm_json}" amd-gcn-ci-isa version)
    string(JSON xspe_gcn_package GET "${xspe_cpm_json}" amd-gcn-ci-isa package)
    string(JSON xspe_gcn_hash GET "${xspe_cpm_json}" amd-gcn-ci-isa hash)
    string(TOLOWER "${xspe_gcn_package}" xspe_gcn_package)
    set(xspe_gcn_pdf "${xspe_sdm_cache}/${xspe_gcn_package}/${xspe_gcn_version}/isa.pdf")
    if(NOT EXISTS "${xspe_gcn_pdf}")
        cpm_download("${xspe_gcn_url}" "${xspe_gcn_pdf}" "${xspe_gcn_hash}")
    endif()
    file(SHA512 "${xspe_gcn_pdf}" xspe_gcn_got)
    if(NOT xspe_gcn_got STREQUAL xspe_gcn_hash)
        message(FATAL_ERROR "${xspe_gcn_pdf} is not AMD's GCN guide ${xspe_gcn_version} cpmfile.json pins (SHA-512 ${xspe_gcn_got})")
    endif()
    file(SHA256 "${xspe_gcn_pdf}" xspe_gcn_sha256)
    set(XSPE_GCN_PDF "${xspe_gcn_pdf}" CACHE INTERNAL "AMD Sea Islands ISA PDF")
    set(XSPE_GCN_SHA256 "${xspe_gcn_sha256}" CACHE INTERNAL "its SHA-256")
    message(STATUS "AMD GCN ISA: ${XSPE_GCN_PDF}")

    # 3dfx's specifications of the Voodoo Graphics (SST-1) and the Voodoo2: PDFs, kept as the SDM is
    # (src/isa/voodoo/gen, tools/vdgen). XSPE_VD_<KEY>_PDF and _SHA256 for keys SST1 and V2.
    foreach(pair "sst1;3dfx-sst1-spec" "v2;3dfx-voodoo2-spec")
        list(GET pair 0 xspe_vd_key)
        list(GET pair 1 xspe_vd_name)
        string(TOUPPER ${xspe_vd_key} xspe_vd_key)
        string(JSON xspe_vd_url GET "${xspe_cpm_json}" ${xspe_vd_name} url)
        string(JSON xspe_vd_version GET "${xspe_cpm_json}" ${xspe_vd_name} version)
        string(JSON xspe_vd_package GET "${xspe_cpm_json}" ${xspe_vd_name} package)
        string(JSON xspe_vd_hash GET "${xspe_cpm_json}" ${xspe_vd_name} hash)
        string(TOLOWER "${xspe_vd_package}" xspe_vd_package)
        get_filename_component(xspe_vd_file "${xspe_vd_url}" NAME)
        set(xspe_vd_pdf "${xspe_sdm_cache}/${xspe_vd_package}/${xspe_vd_version}/${xspe_vd_file}")
        if(NOT EXISTS "${xspe_vd_pdf}")
            cpm_download("${xspe_vd_url}" "${xspe_vd_pdf}" "${xspe_vd_hash}")
        endif()
        file(SHA512 "${xspe_vd_pdf}" xspe_vd_got)
        if(NOT xspe_vd_got STREQUAL xspe_vd_hash)
            message(FATAL_ERROR "${xspe_vd_pdf} is not 3dfx's ${xspe_vd_name} ${xspe_vd_version} cpmfile.json pins (SHA-512 ${xspe_vd_got})")
        endif()
        file(SHA256 "${xspe_vd_pdf}" xspe_vd_sha256)
        set(XSPE_VD_${xspe_vd_key}_PDF "${xspe_vd_pdf}" CACHE INTERNAL "3dfx ${xspe_vd_name} PDF")
        set(XSPE_VD_${xspe_vd_key}_SHA256 "${xspe_vd_sha256}" CACHE INTERNAL "its SHA-256")
        message(STATUS "3dfx ${xspe_vd_name}: ${xspe_vd_pdf}")
    endforeach()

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

    # the Maxwell GPU's class tables (src/isa/maxwell/gen, tools/mxgen): NVIDIA's class headers (MIT)
    AddJsonPackage(NAME open-gpu-doc DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_OPEN_GPU_DOC_DIR "${open-gpu-doc_SOURCE_DIR}" CACHE INTERNAL "open-gpu-doc")
    message(STATUS "open-gpu-doc: ${XSPE_OPEN_GPU_DOC_DIR}")

    # the MIPS encodings (src/isa/mips/gen, tools/mipsgen): GNU binutils' opcode table
    AddJsonPackage(NAME binutils DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_MIPS_OPC "${binutils_SOURCE_DIR}/opcodes/mips-opc.c" CACHE INTERNAL "binutils' MIPS opcode table")
    message(STATUS "MIPS opcode table: ${XSPE_MIPS_OPC}")
    # the 680x0 encodings (src/isa/m68k/gen, tools/m68kgen): the same binutils
    set(XSPE_BINUTILS_DIR "${binutils_SOURCE_DIR}" CACHE INTERNAL "binutils' sources")
    set(XSPE_M68K_OPC "${binutils_SOURCE_DIR}/opcodes/m68k-opc.c" CACHE INTERNAL "binutils' 680x0 opcode table")
    # the PDP-11 encodings (src/isa/pdp11/gen, tools/pdp11gen): the same binutils
    set(XSPE_PDP11_OPC "${binutils_SOURCE_DIR}/opcodes/pdp11-opc.c" CACHE INTERNAL "binutils' PDP-11 opcode table")
    # the Alpha encodings (src/isa/alpha/gen, tools/alphagen): the same binutils
    set(XSPE_ALPHA_OPC "${binutils_SOURCE_DIR}/opcodes/alpha-opc.c" CACHE INTERNAL "binutils' Alpha opcode table")
endif()

# Test data (not generator inputs): Tom Harte's SingleStepTests for the 6502
# family, the per-instruction states and bus cycles the tests m6502_sst_*
# compare the description with (tests/isa/m6502/tests.cmake). Large (2.3
# GB in the CPM cache): fetched only with XSPE_M6502_SST=ON; the tests
# sample it (4 cases per opcode) and are left out without it. XSPE_SST65X02_DIR and
# XSPE_SST65816_DIR may name checkouts instead.
option(XSPE_M6502_SST "Fetch the SingleStepTests of the 6502 family (65x02, 65816) for the m6502_sst tests" OFF)
if(XSPE_M6502_SST)
    if(NOT DEFINED CPM_SOURCE_CACHE AND DEFINED ENV{CPM_SOURCE_CACHE})
        set(CPM_SOURCE_CACHE "$ENV{CPM_SOURCE_CACHE}" CACHE PATH "Directory to download CPM dependencies")
    endif()
    list(APPEND CMAKE_MODULE_PATH "${PROJECT_SOURCE_DIR}/cmake/cpmutil")
    include(CPMUtil)
    AddJsonPackage(NAME sst-65x02 DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_SST65X02_DIR "${sst65x02_SOURCE_DIR}" CACHE PATH "a SingleStepTests/65x02 checkout" FORCE)
    AddJsonPackage(NAME sst-65816 DOWNLOAD_ONLY FORCE_BUNDLED_PACKAGE ON)
    set(XSPE_SST65816_DIR "${sst65816_SOURCE_DIR}" CACHE PATH "a SingleStepTests/65816 checkout" FORCE)
    message(STATUS "SingleStepTests: ${XSPE_SST65X02_DIR} ${XSPE_SST65816_DIR}")
endif()
