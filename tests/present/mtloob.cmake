# SPDX-License-Identifier: GPL-3.0-or-later
# The stderr gate of the live Metal tests (mtlenv.cmake) finds a shader that reads past its buffer, and finds nothing
# in the same shader inside it. Run with -DCC -DOUT.
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/mtlenv.cmake)
file(MAKE_DIRECTORY "${OUT}")
execute_process(COMMAND ${CC} -x objective-c -fno-objc-arc -O2 -Wall -Wextra -Werror
        ${CMAKE_CURRENT_LIST_DIR}/mtloob.m -framework Metal -framework Foundation -o ${OUT}/mtloob
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mtloob.m compile failed (${rc}): ${err}")
endif()
foreach(case "3 FALSE" "1000 TRUE")
    separate_arguments(case)
    list(GET case 0 index)
    list(GET case 1 want)
    execute_process(COMMAND ${CMAKE_COMMAND} -E env ${mtl_validation_env} "${OUT}/mtloob" ${index}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "mtloob ${index} failed (${rc}): ${out}\n${err}")
    endif()
    mtl_validation_found(found "${err}")
    if(NOT found STREQUAL want)
        message(FATAL_ERROR "element ${index} of 4: found ${found}, not ${want}, in: ${err}")
    endif()
    message(STATUS "element ${index} of 4: found ${found}, ${out}")
endforeach()
