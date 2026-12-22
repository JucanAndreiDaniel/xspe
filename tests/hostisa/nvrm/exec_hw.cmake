# SPDX-License-Identifier: GPL-3.0-or-later
# Compiles GRV RVSDG shaders by the GRV compiler, lowers exec_hw.lisp against platform + nvrm resolutes,
# and verifies live Linux NVRM SM75/SM86/SM89 compute execution and Pascal compute execution (skipping when
# /dev/nvidiactl is absent).
#
# cmake -DCTIL=... -DCTIL_OPTS=... -DCTIL_GEN_OPTS=... -DCC=... -DRT=<resolute dir> "-DGEN_INPUT=..." "-DGEN61_INPUT=..." "-DINPUT=..." -DRUNNER=... -DOUT=<dir> [-DPREFIX=...] -P exec_hw.cmake
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
if(NOT DEFINED CTIL OR NOT DEFINED CC OR NOT DEFINED RT OR NOT DEFINED GEN_INPUT OR NOT DEFINED INPUT OR NOT DEFINED RUNNER OR NOT DEFINED OUT)
    message(FATAL_ERROR "exec_hw.cmake requires CTIL, CC, RT, GEN_INPUT, INPUT, RUNNER, OUT")
endif()
set(_ctil_opts ${CTIL_OPTS})
include(${CMAKE_CURRENT_LIST_DIR}/../../prefix.cmake)
file(MAKE_DIRECTORY "${OUT}")
separate_arguments(GEN_INPUT)
separate_arguments(INPUT)
# the kernels for SM75 and later (GEN_INPUT), then for Pascal (GEN61_INPUT): the runner takes the device's
separate_arguments(GEN61_INPUT)
foreach(g GEN GEN61)
    execute_process(COMMAND ${CTIL} --eval ${ctil_cache_args} ${CTIL_GEN_OPTS} ${${g}_INPUT}
        OUTPUT_FILE ${OUT}/kernels_${g}.lisp ERROR_VARIABLE gen_err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "exec_hw ${g} failed (${rc}): ${gen_err}")
    endif()
endforeach()
execute_process(COMMAND ${CTIL} --emit ${OUT}/nvrm_exec_hw.c ${ctil_cache_args} ${ctil_prefix} -R ${host_res},nvrm ${INPUT} ${OUT}/kernels_GEN.lisp ${OUT}/kernels_GEN61.lisp ${RUNNER}
        ERROR_VARIABLE emit_err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit nvrm_exec_hw.c failed (${rc}): ${emit_err}")
endif()
xspe_cc_build(${OUT}/nvrm_exec_hw${host_exe}
    FLAGS -std=c99 -O2 -Wall -Wextra -Werror ${cc_prefix} ${host_inc} -I${RT}/nvrm
        -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter -Wno-unused-function
        -Wno-unused-but-set-variable
    SOURCES ${RT}/nvrm/nvrm.c ${host_src} ${OUT}/nvrm_exec_hw.c
    LINK ${host_libs})
execute_process(COMMAND ${OUT}/nvrm_exec_hw${host_exe} OUTPUT_VARIABLE run_out ERROR_VARIABLE run_err RESULT_VARIABLE rc)
message(STATUS "${run_out}${run_err}")
if(NOT rc EQUAL 0 OR "${run_out}" MATCHES "nvrm_exec_hw: FAIL")
    message(FATAL_ERROR "nvrm_exec_hw failed (${rc}):\n${run_out}${run_err}")
endif()
if(NOT "${run_out}" MATCHES "SKIP: " AND NOT "${run_out}" MATCHES "nvrm_exec_hw: PASS")
    message(FATAL_ERROR "nvrm_exec_hw unexpected output:\n${run_out}${run_err}")
endif()
