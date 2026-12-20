# SPDX-License-Identifier: GPL-3.0-or-later
# Emits tests/hostisa/nvrm/probe.lisp against platform + nvrm resolutes, verifies standalone C99
# compilation of nvrm.c, and runs live on /dev/nvidiactl + /dev/nvidia* (skipping when absent).
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> "-DINPUT=..." -DOUT=<dir> [-DPREFIX=...] -P probe.cmake
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CC_LAUNCHER} ${CC} -std=c99 -O2 -Wall -Wextra -Werror ${cc_prefix}
        ${host_inc} -I${RT}/nvrm -c ${RT}/nvrm/nvrm.c -o ${OUT}/nvrm_standalone.o
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling standalone nvrm.c failed (${rc}): ${err}${out}")
endif()
execute_process(COMMAND ${CTIL} --emit ${OUT}/nvrm_probe.c ${ctil_cache_args} ${ctil_prefix} -R ${host_res},nvrm ${INPUT}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed (${rc}): ${err}${out}")
endif()
xspe_cc_build(${OUT}/nvrm_probe${host_exe}
    FLAGS -std=c99 -O2 -Wall -Wextra -Werror ${cc_prefix} ${host_inc} -I${RT}/nvrm
        -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter -Wno-unused-function
        -Wno-unused-but-set-variable
    SOURCES ${RT}/nvrm/nvrm.c ${host_src} ${OUT}/nvrm_probe.c
    LINK ${host_libs})
execute_process(COMMAND ${OUT}/nvrm_probe${host_exe} OUTPUT_VARIABLE run_out ERROR_VARIABLE run_err RESULT_VARIABLE rc)
message(STATUS "${run_out}${run_err}")
if(NOT rc EQUAL 0 OR "${run_out}" MATCHES "nvrm_probe: FAIL")
    message(FATAL_ERROR "nvrm_probe failed (${rc}):\n${run_out}${run_err}")
endif()
if(NOT "${run_out}" MATCHES "SKIP: " AND NOT "${run_out}" MATCHES "nvrm_probe: PASS")
    message(FATAL_ERROR "nvrm_probe did not report PASS or SKIP:\n${run_out}${run_err}")
endif()
