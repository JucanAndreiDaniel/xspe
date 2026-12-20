# SPDX-License-Identifier: GPL-3.0-or-later
# Checks src/hostisa/nvrm/{rm,linux}.lisp wire struct layouts and Linux _IOWR('F', ...) ioctl numbers
# against independent C99 definitions derived from [NVRM-ABI] 620.85.02 MIT headers.
# cmake -DCTIL=... -DCC=... "-DINPUT=..." -DOUT=dir -P kmdlayout.cmake
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --eval ${ctil_cache_args} ${INPUT} OUTPUT_FILE ${OUT}/kmdlayout.c ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil failed (${rc}): ${err}")
endif()
xspe_cc_build(${OUT}/kmdlayout${CMAKE_EXECUTABLE_SUFFIX}
    FLAGS -std=c99 -Wall -Wextra -Werror
    SOURCES ${OUT}/kmdlayout.c)
execute_process(COMMAND ${OUT}/kmdlayout${CMAKE_EXECUTABLE_SUFFIX} OUTPUT_VARIABLE out RESULT_VARIABLE rc)
message(STATUS "${out}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "src/hostisa/nvrm layout check failed:\n${out}")
endif()
