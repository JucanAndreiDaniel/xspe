# SPDX-License-Identifier: GPL-3.0-or-later
# Emits tests/hostisa/nvrm/present_hw.lisp against platform + nvrm + headless screen,
# compiles with C99, and exercises GPU clears, blits, triangle rasterisation and compute on Linux SM75/SM86/SM89 (skipping on Pascal
# until its SASS encodings are described).
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/nvrm_present_hw.c ${ctil_cache_args} ${ctil_prefix} -R ${host_res},nvrm,screen ${INPUT}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed (${rc}): ${err}${out}")
endif()
xspe_cc_build(${OUT}/nvrm_present_hw${host_exe}
    FLAGS -std=c99 -O2 -Wall -Wextra -Werror ${cc_prefix} -DCTIL_WIN_SYSTEM=0 -DCTIL_WIN_N=1 -DCTIL_SCREENS=1
        ${host_inc} -I${RT}/nvrm -I${RT}/screen -I${RT}/window -Wno-unused-variable
        -Wno-unused-label -Wno-unused-parameter -Wno-unused-function -Wno-unused-but-set-variable
    SOURCES ${RT}/nvrm/nvrm.c ${RT}/screen/screen.c ${host_src}
        ${OUT}/nvrm_present_hw.c
    LINK ${host_libs})
execute_process(COMMAND ${OUT}/nvrm_present_hw${host_exe} OUTPUT_VARIABLE run_out ERROR_VARIABLE run_err RESULT_VARIABLE rc)
message(STATUS "${run_out}${run_err}")
if(NOT rc EQUAL 0 OR "${run_out}" MATCHES "nvrm_present_hw: FAIL")
    message(FATAL_ERROR "nvrm_present_hw failed (${rc}):\n${run_out}${run_err}")
endif()
if(NOT "${run_out}" MATCHES "SKIP: " AND NOT "${run_out}" MATCHES "nvrm_present_hw: PASS")
    message(FATAL_ERROR "nvrm_present_hw did not report PASS or SKIP:\n${run_out}${run_err}")
endif()
