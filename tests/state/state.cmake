# SPDX-License-Identifier: GPL-3.0-or-later
# state.cmake - tests/state/state.c in a folder made new for it
#   cmake -DPROG=<state_*> -DOUT=<folder> -P state.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
file(REAL_PATH ${OUT} dir)
execute_process(COMMAND ${PROG} ${dir} RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE out)
message(STATUS "${out}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "state: exit ${rc}")
endif()
