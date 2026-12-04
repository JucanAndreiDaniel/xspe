# SPDX-License-Identifier: GPL-3.0-or-later
# isplans.cmake: a pair's instruction selection plans, searched once per
# build (they depend only on the descriptions, the cost model and the build
# CPU) and written as Lisp that the kit's lowering loads instead of
# searching again (src/isel/ppcx86.lisp, *ppu-x86-tilings*).
#
#   cmake -DCTIL=ctil "-DINPUT=files..." -DSCRIPT=cmake/isplans.lisp -DOUT=<file> [-DWORKERS=n] -P isplans.cmake
#
# WORKERS: the worker processes of the search (CTIL_WORKERS, docs/ctil.md).
cmake_minimum_required(VERSION 3.28)
foreach(v CTIL INPUT SCRIPT OUT)
    if(NOT DEFINED ${v})
        message(FATAL_ERROR "isplans.cmake: -D${v}=... is required")
    endif()
endforeach()
if(DEFINED WORKERS)
    set(ENV{CTIL_WORKERS} ${WORKERS})
endif()
execute_process(COMMAND ${CTIL} --eval ${INPUT} ${SCRIPT}
    OUTPUT_FILE ${OUT}.tmp RESULT_VARIABLE rc ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "isplans: ctil failed: ${err}")
endif()
if(err)
    message(STATUS "${err}")
endif()
file(COPY_FILE ${OUT}.tmp ${OUT} ONLY_IF_DIFFERENT)
file(REMOVE ${OUT}.tmp)
