# SPDX-License-Identifier: GPL-3.0-or-later
# gcc.c-torture for xcc (XSPE_GCC_TORTURE, cmake/torture.cmake): each set in shards, which run side by side under
# ctest -j, then its check against tests/golden/xcc_torture_<set>.out (tests/xcc/torture.cmake). x86-64 Linux, where
# xcc writes an executable that runs here.
if(XSPE_GCC_TORTURE_ROOT AND XSPE_BUILD_XCC AND TARGET cbcaot AND CMAKE_SYSTEM_NAME STREQUAL "Linux"
   AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64)$")
    set(XSPE_GCC_TORTURE_LEVEL -O2 CACHE STRING "the one level of optimisation the gcc.c-torture tests run xcc at")
    set(xcc_torture_shards 8)
    set(xcc_torture_out ${CMAKE_CURRENT_BINARY_DIR}/torture)
    math(EXPR xcc_torture_last "${xcc_torture_shards} - 1")
    foreach(set compile execute ieee builtins)
        foreach(k RANGE ${xcc_torture_last})
            add_test(NAME xcc_torture_${set}_shard${k}
                COMMAND ${CMAKE_COMMAND} -DXCC=$<TARGET_FILE:xcc> -DROOT=${XSPE_GCC_TORTURE_ROOT} -DSET=${set}
                    -DSHARD=${k} -DSHARDS=${xcc_torture_shards} -DOUT=${xcc_torture_out}
                    -DLEVEL=${XSPE_GCC_TORTURE_LEVEL} -P ${CMAKE_CURRENT_LIST_DIR}/torture.cmake)
            set_tests_properties(xcc_torture_${set}_shard${k} PROPERTIES FIXTURES_SETUP xcc_torture_${set}
                LABELS torture TIMEOUT 3600)
        endforeach()
        add_test(NAME xcc_torture_${set}
            COMMAND ${CMAKE_COMMAND} -DMODE=check -DSET=${set} -DSHARDS=${xcc_torture_shards} -DOUT=${xcc_torture_out}
                -DEXPECTED=${PROJECT_SOURCE_DIR}/tests/golden/xcc_torture_${set}.out -DACCEPT=${XSPE_ACCEPT}
                -P ${CMAKE_CURRENT_LIST_DIR}/torture.cmake)
        set_tests_properties(xcc_torture_${set} PROPERTIES FIXTURES_REQUIRED xcc_torture_${set} LABELS torture)
    endforeach()
endif()
