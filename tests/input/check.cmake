# SPDX-License-Identifier: GPL-3.0-or-later
# xspe_test_input (tests/input.cmake), configured three ways: an empty input
# leaves its test out and says so, a missing one stops configure naming it,
# a present one registers the test.
# cmake -DSRC=<tests/input> -DOUT=<dir> -P check.cmake
function(configure name value)
    file(REMOVE_RECURSE ${OUT}/${name})
    execute_process(COMMAND ${CMAKE_COMMAND} -S ${SRC} -B ${OUT}/${name} "-DXSPE_T=${value}"
        RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
    set(rc ${rc} PARENT_SCOPE)
    # CMake wraps a long message: one space for every run of blanks and newlines
    string(REGEX REPLACE "[ \t\r\n]+" " " text "${out}${err}")
    set(text "${text}" PARENT_SCOPE)
endfunction()
file(MAKE_DIRECTORY ${OUT})
configure(empty "")
if(NOT rc EQUAL 0 OR NOT text MATCHES "t_one: not registered, XSPE_T is empty")
    message(FATAL_ERROR "empty input: rc ${rc}, no 'not registered' line:\n${text}")
endif()
configure(missing "${OUT}/no-such-file")
if(rc EQUAL 0 OR NOT text MATCHES "XSPE_T=${OUT}/no-such-file does not exist")
    message(FATAL_ERROR "missing input: rc ${rc}, no error naming it:\n${text}")
endif()
file(WRITE ${OUT}/present.txt "x")
configure(present "${OUT}/present.txt")
if(NOT rc EQUAL 0 OR NOT text MATCHES "t_one registered with ${OUT}/present.txt")
    message(FATAL_ERROR "present input: rc ${rc}, not registered:\n${text}")
endif()
message("empty: left out and said; missing: configure stopped naming it; present: registered")
