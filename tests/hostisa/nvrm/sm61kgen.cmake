# SPDX-License-Identifier: GPL-3.0-or-later
# Assembles src/hostisa/nvrm/sm61k.lisp's kernels with the ISA (XSPE_NVSASS_SM61) and compares the words with the
# committed gen/sm61k.lisp, or writes them there with ACCEPT (-DXSPE_ACCEPT=ON).
#   cmake -DCTIL=... -DCTIL_OPTS=... "-DINPUT=..." -DGEN=<gen/sm61k.lisp> -DOUT=<file> [-DACCEPT=ON] -P sm61kgen.cmake
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
execute_process(COMMAND ${CTIL} --eval ${ctil_cache_args} ${INPUT} OUTPUT_FILE ${OUT} ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "assembling sm61k.lisp failed (${rc}): ${err}")
endif()
if(ACCEPT)
    configure_file(${OUT} ${GEN} COPYONLY)
    return()
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files --ignore-eol ${OUT} ${GEN} RESULT_VARIABLE d)
if(NOT d EQUAL 0)
    message(FATAL_ERROR "${GEN} is not what sm61k.lisp's instructions assemble to: diff -u ${GEN} ${OUT}")
endif()
