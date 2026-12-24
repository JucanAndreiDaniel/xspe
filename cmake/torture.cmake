# SPDX-License-Identifier: GPL-3.0-or-later
# GCC's torture tests for tools/xcc (tests/xcc/torture.cmake): gcc/testsuite/gcc.c-torture of the pinned GCC release
# ([GCC-TORTURE]), and the few files of the testsuite that its tests include. The release is pinned in cpmfile.json,
# kept in the package cache and unpacked into the build folder; it is GPL-3.0-or-later test data, never in git.
# Off by default:
#   XSPE_GCC_TORTURE_ROOT   the unpacked gcc.c-torture, or empty
include_guard(GLOBAL)
option(XSPE_GCC_TORTURE "fetch GCC's release and add xcc's gcc.c-torture tests (tests/xcc)" OFF)
set(XSPE_GCC_TORTURE_ROOT "")
if(XSPE_GCC_TORTURE)
    include(${CMAKE_CURRENT_LIST_DIR}/cpmfile.cmake)
    file(READ "${PROJECT_SOURCE_DIR}/cpmfile.json" xspe_torture_json)
    xspe_cpm_file("${xspe_torture_json}" gcc-testsuite xspe_torture_tar "xcc's gcc.c-torture tests are not added")
    if(xspe_torture_tar)
        string(JSON xspe_torture_ver GET "${xspe_torture_json}" gcc-testsuite version)
        set(xspe_torture_dir ${PROJECT_BINARY_DIR}/gcc-torture)
        set(xspe_torture_suite gcc-${xspe_torture_ver}/gcc/testsuite)
        set(xspe_torture_stamp ${xspe_torture_dir}/${xspe_torture_ver}.unpacked)
        if(NOT EXISTS ${xspe_torture_stamp})
            file(REMOVE_RECURSE ${xspe_torture_dir})
            # the files of gcc.dg and gcc.target are those that a torture test includes by "../../"
            set(xspe_torture_patterns "${xspe_torture_suite}/gcc.c-torture/*")
            foreach(f gcc.dg/20030309-1.c gcc.dg/pr98304-1.c gcc.dg/tree-ssa/pr105777.c gcc.dg/tree-ssa/pr109938.c
                    gcc.dg/tree-ssa/pr109986.c gcc.dg/tree-ssa/pr30314.c gcc.target/powerpc/ppc-switch-2.c)
                list(APPEND xspe_torture_patterns "${xspe_torture_suite}/${f}")
            endforeach()
            file(ARCHIVE_EXTRACT INPUT ${xspe_torture_tar} DESTINATION ${xspe_torture_dir}
                PATTERNS ${xspe_torture_patterns})
            file(TOUCH ${xspe_torture_stamp})
        endif()
        set(XSPE_GCC_TORTURE_ROOT ${xspe_torture_dir}/${xspe_torture_suite}/gcc.c-torture)
    endif()
endif()
