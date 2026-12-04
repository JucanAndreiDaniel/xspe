# SPDX-License-Identifier: GPL-3.0-or-later
# Boot a real disc image in the compiled program, interpreted and with the
# recompiler, and require the same end (instructions run, stop, pc, state).
# Prints "SKIP: ..." (the test is then skipped) when the image is absent.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DOUT=<dir>
#       -DDISC=<image> -DINPUT="a;b" -P disc.cmake
if(NOT EXISTS "${DISC}")
    message("SKIP: no disc image at ${DISC}")
    return()
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/rec_disc.c ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
execute_process(COMMAND ${CC} -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label
        -Wno-unused-parameter -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix}
        -I${RT}/common -I${RT}/unix ${OUT}/rec_disc.c ${RT}/unix/unix.c ${RT}/unix/media.c -lm -pthread
        -o ${OUT}/rec_disc
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the generated C failed: ${err}")
endif()
# level 0: to the first HLE function without a body; 2: past every stub.
# Interpreted twice, then recompiled: each run from an empty guest file
# system of its own (./kit-fs: what one run writes, the next would read), so
# the three must end alike, the deterministic scheduler's clock and time
# base (src/sys/ps3/lv2/sched.lisp) being the same in every run.
foreach(level 0 2)
    foreach(mode interp interp2 rec)
        string(REPLACE "2" "" arg ${mode})
        set(dir ${OUT}/run-${mode}-${level})
        file(REMOVE_RECURSE ${dir})
        file(MAKE_DIRECTORY ${dir})
        execute_process(COMMAND ${OUT}/rec_disc ${DISC} ${arg} ${level} WORKING_DIRECTORY ${dir}
            OUTPUT_VARIABLE out_${mode} ERROR_VARIABLE err RESULT_VARIABLE rc)
        if(NOT rc EQUAL 0)
            message(FATAL_ERROR "${mode} ${level} failed (${rc}): ${err}")
        endif()
        string(REGEX MATCH "ran [^\n]*" end_${mode} "${out_${mode}}")
        string(REGEX MATCH "time [^\n]*" time_${mode} "${out_${mode}}")
        string(REGEX MATCH "blocks [^\n]*" blocks_${mode} "${out_${mode}}")
    endforeach()
    message("level ${level}: ${end_interp}\n  interpreter ${time_interp}, recompiled ${time_rec}; ${blocks_rec}")
    if(end_interp STREQUAL "" OR NOT end_interp STREQUAL end_interp2)
        message(FATAL_ERROR "the second interpreted run ends elsewhere: ${end_interp2}")
    endif()
    if(NOT end_interp STREQUAL end_rec)
        message(FATAL_ERROR "the recompiled run ends elsewhere: ${end_rec}")
    endif()
endforeach()
