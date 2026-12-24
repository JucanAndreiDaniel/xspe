# SPDX-License-Identifier: GPL-3.0-or-later
# os_unix_kit: makes the header, compiles kit.c against it and the host's, and runs it.
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CMAKE_COMMAND} -DCTIL=${CTIL} -DCTIL_OPTS=${CTIL_OPTS} "-DINPUT=${INPUT}"
    -DSETS=unix_system=linux-x86-64 -DOUT=${OUT}/linux_x86_64.h
    -P ${CMAKE_CURRENT_LIST_DIR}/../../../tools/isagen/buildgen.cmake RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "os_unix_kit: no header")
endif()
execute_process(COMMAND ${CC} -std=gnu11 -Wall -Werror -D_GNU_SOURCE -I${OUT} ${SRC} -o ${OUT}/kit RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "os_unix_kit: the header disagrees with the host's")
endif()
execute_process(COMMAND ${OUT}/kit RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "os_unix_kit: the kit's call ${rc} failed")
endif()
