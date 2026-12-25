# SPDX-License-Identifier: GPL-3.0-or-later
# The flattened devicetree (src/lib/fdt) and its tools (tools/fdt). Run them with ctest -R fdt.
set(fdt_dir ${CMAKE_CURRENT_LIST_DIR})
# A machine's tree made with the builder (an arm64 virt-like board), its source and blob, the builder's refusals;
# and the blob reader on a blob broken one way at a time. Evaluated and lowered (both print the same).
foreach(t build blob)
    set(fdt_${t} ${XSPE_CORE} ${XSPE_LIB} ${XSPE_FDT} ${fdt_dir}/${t}.lisp)
    xspe_eval_test(fdt_${t} ${fdt_${t}} ${fdt_dir}/run.lisp)
    xspe_lower_run(lower_fdt_${t} fdt_${t} NO_ECL ${fdt_${t}})
endforeach()
# the tools' tests, against dtc too: only in a build of tools/fdt (-DXSPE_BUILD_FDT=ON, unix)
if(NOT XSPE_BUILD_FDT OR NOT XSPE_PLATFORM STREQUAL "unix" OR WIN32)
    return()
endif()
set(fdt_tool -DXDTC=$<TARGET_FILE:xdtc> -DXFDTDUMP=$<TARGET_FILE:xfdtdump> -DXFDTGET=$<TARGET_FILE:xfdtget>
    -DXFDTPUT=$<TARGET_FILE:xfdtput>)
set(fdt_sources base types phandle phfixed expr merge overlay omit include)
# each source as xdtc prints it and as xfdtdump prints its blob, held to tests/golden/fdt_dts_<name>.out
foreach(s ${fdt_sources})
    add_test(NAME fdt_dts_${s}
        COMMAND ${CMAKE_COMMAND} -DMODE=golden ${fdt_tool} -DIN=${fdt_dir}/dts/${s}.dts
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/${s} -DEXPECTED=${XSPE_GOLDEN_DIR}/fdt_dts_${s}.out
            ${xspe_golden_args} -P ${fdt_dir}/tool.cmake)
    set_tests_properties(fdt_dts_${s} PROPERTIES LABELS golden)
endforeach()
# sources xdtc refuses: what it says, held to tests/golden/fdt_dts_errors.out
file(GLOB fdt_bad ${fdt_dir}/bad/*.dts)
list(SORT fdt_bad)
add_test(NAME fdt_dts_errors
    COMMAND ${CMAKE_COMMAND} -DMODE=errors ${fdt_tool} "-DIN=${fdt_bad}" -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/bad
        -DEXPECTED=${XSPE_GOLDEN_DIR}/fdt_dts_errors.out -DEXPECT_NONZERO=ON ${xspe_golden_args} -P ${fdt_dir}/tool.cmake)
set_tests_properties(fdt_dts_errors PROPERTIES LABELS golden)
# dtc 1.7.1 and its fdtdump, fdtget and fdtput ([DTC171], docs/refs.md) as references: not BSD's dtc of
# /usr/bin, which is another program; the tests are left out where they are not installed
find_program(XSPE_DTC dtc PATHS /usr/local/bin NO_DEFAULT_PATH)
find_program(XSPE_FDTDUMP fdtdump PATHS /usr/local/bin NO_DEFAULT_PATH)
find_program(XSPE_FDTGET fdtget PATHS /usr/local/bin NO_DEFAULT_PATH)
find_program(XSPE_FDTPUT fdtput PATHS /usr/local/bin NO_DEFAULT_PATH)
if(NOT XSPE_DTC OR NOT XSPE_FDTDUMP OR NOT XSPE_FDTGET OR NOT XSPE_FDTPUT)
    message(STATUS "fdt: the tests against dtc 1.7.1 are not registered: dtc, fdtdump, fdtget and fdtput are not "
        "all in /usr/local/bin")
    return()
endif()
execute_process(COMMAND ${XSPE_DTC} --version OUTPUT_VARIABLE fdt_dtc_version ERROR_QUIET)
if(NOT fdt_dtc_version MATCHES "Version: DTC 1\\.7\\.")
    message(STATUS "fdt: the tests against dtc 1.7.1 are not registered: ${XSPE_DTC} is not dtc 1.7")
    return()
endif()
set(fdt_ref -DDTC=${XSPE_DTC} -DFDTDUMP=${XSPE_FDTDUMP} -DFDTGET=${XSPE_FDTGET} -DFDTPUT=${XSPE_FDTPUT})
# the blobs byte for byte dtc's, under its layout options
set(fdt_opts "|-@|-@ -H both|-L -H epapr|-p 100 -a 64|-S 2000|-R 3 -b 2 -V 16")
foreach(s ${fdt_sources})
    add_test(NAME fdt_dtc_${s}
        COMMAND ${CMAKE_COMMAND} -DMODE=dtc ${fdt_tool} ${fdt_ref} -DIN=${fdt_dir}/dts/${s}.dts "-DOPTS=${fdt_opts}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/dtc_${s} -P ${fdt_dir}/tool.cmake)
endforeach()
# the builder's tree (tests/golden/fdt_build.out): its source compiled by dtc gives the blob the builder made, of
# the size and Adler-32 fdt_build prints
add_test(NAME fdt_dtc_build
    COMMAND ${CMAKE_COMMAND} -DMODE=build ${fdt_tool} ${fdt_ref} -DIN=${XSPE_GOLDEN_DIR}/fdt_build.out
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/build -P ${fdt_dir}/tool.cmake)
# fdtget's and fdtput's answers, for the commands of get.txt and put.txt
add_test(NAME fdt_dtc_get
    COMMAND ${CMAKE_COMMAND} -DMODE=get ${fdt_tool} ${fdt_ref} -DIN=${fdt_dir}/dts/base.dts -DCMDS=${fdt_dir}/get.txt
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/get -P ${fdt_dir}/tool.cmake)
add_test(NAME fdt_dtc_put
    COMMAND ${CMAKE_COMMAND} -DMODE=put ${fdt_tool} ${fdt_ref} -DIN=${fdt_dir}/dts/base.dts -DCMDS=${fdt_dir}/put.txt
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/put -P ${fdt_dir}/tool.cmake)
# the trees QEMU makes for its virt boards, read and written as dtc does (dumpdtb: QEMU stops before it runs)
foreach(q aarch64 riscv64)
    find_program(XSPE_QEMU_${q} qemu-system-${q})
    if(XSPE_QEMU_${q})
        add_test(NAME fdt_qemu_${q}
            COMMAND ${CMAKE_COMMAND} -DMODE=qemu ${fdt_tool} ${fdt_ref} -DQEMU=${XSPE_QEMU_${q}} -DMACHINE=virt
                -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/qemu_${q} -P ${fdt_dir}/tool.cmake)
    else()
        message(STATUS "fdt: fdt_qemu_${q} is not registered: no qemu-system-${q}")
    endif()
endforeach()
# Linux's devicetree sources, as FreeBSD's tree carries them (sys/contrib/device-tree), when given: every one of
# XSPE_FDT_LINUX_STEP's through cpp, then compiled by dtc and xdtc (tests/lib/fdt/linux.cmake)
include(${PROJECT_SOURCE_DIR}/tests/input.cmake)
xspe_test_input(XSPE_FDT_LINUX PATH "a Linux devicetree tree (src/ and include/), e.g. /usr/src/sys/contrib/device-tree"
    fdt_linux)
if(XSPE_FDT_LINUX_GIVEN)
    set(XSPE_FDT_LINUX_STEP 10 CACHE STRING "fdt_linux takes every one of this many .dts files")
    add_test(NAME fdt_linux
        COMMAND ${CMAKE_COMMAND} ${fdt_tool} ${fdt_ref} -DTREE=${XSPE_FDT_LINUX} -DSTEP=${XSPE_FDT_LINUX_STEP}
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/fdt/linux -P ${fdt_dir}/linux.cmake)
endif()
