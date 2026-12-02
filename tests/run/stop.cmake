# SPDX-License-Identifier: GPL-3.0-or-later
# An emulator binary that runs on (stop.lisp, with the unix and vulkan
# resolutes, no GPU used) is sent SIGTERM: it must end with status 143 and
# say so, from its run loop; with --stuck (a run that never returns to the
# loop) it must end anyway, 5 s later, saying that it was still running; a
# second SIGTERM ends it at once.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files" -DOUT=dir -P stop.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/stop.c -R unix,vulkan ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
set(flags -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter
    -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix})
execute_process(COMMAND ${CC} ${flags} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${VKINC}
        ${OUT}/stop.c ${RT}/unix/unix.c ${RT}/unix/media.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm -pthread -o ${OUT}/stop
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the binary failed: ${err}")
endif()
# One SIGTERM after 1 s (sh's kill; coreutils' timeout signals the process
# group too, which is two), KILL 20 s later if the binary is still there
# (then the status is 137 and the test fails)
set(one_term "\"$0\" --no-gpu $1 image & p=$!; sleep 1; kill -TERM $p; (sleep 20; kill -KILL $p) >/dev/null 2>&1 & k=$!; wait $p; r=$?; kill $k 2>/dev/null; exit $r")
foreach(mode run stuck twice)
    set(arg)
    set(script ${one_term})
    if(mode STREQUAL "stuck")
        set(arg --stuck)
    elseif(mode STREQUAL "twice")
        set(script "\"$0\" --no-gpu --stuck image & p=$!; sleep 1; kill -TERM $p; sleep 1; kill -TERM $p; wait $p")
    endif()
    string(TIMESTAMP t0 "%s")
    execute_process(COMMAND sh -c "${script}" ${OUT}/stop ${arg}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    string(TIMESTAMP t1 "%s")
    math(EXPR took "${t1} - ${t0}")
    message("${mode}: exit ${rc} after about ${took} s\n${out}${err}")
    if(NOT rc EQUAL 143)
        message(FATAL_ERROR "${mode}: the binary ended with status ${rc}, not 143 (SIGTERM's)")
    endif()
    if(mode STREQUAL "run" AND NOT out MATCHES "run: stopped by signal 15")
        message(FATAL_ERROR "run: no \"run: stopped by signal 15\" in its output")
    endif()
    if(mode STREQUAL "stuck" AND NOT err MATCHES "still running 5 s after the stop signal: ended")
        message(FATAL_ERROR "stuck: no \"still running 5 s after the stop signal: ended\" on the error stream")
    endif()
    if(mode STREQUAL "run" AND took GREATER 4)
        message(FATAL_ERROR "run: ${took} s after the signal: the run loop did not stop at once")
    endif()
    if(mode STREQUAL "stuck" AND (took LESS 5 OR took GREATER 10))
        message(FATAL_ERROR "stuck: ended after ${took} s, not after its grace of 5 s")
    endif()
    if(mode STREQUAL "twice" AND took GREATER 4)
        message(FATAL_ERROR "twice: the second SIGTERM did not end the binary at once (${took} s)")
    endif()
endforeach()
