# SPDX-License-Identifier: GPL-3.0-or-later
# The run's watchdog (src/run/machine.lisp): a machine whose guest runs on
# with no new frame (watchdog.lisp, --livelock) gets its stall dump once,
# after --watchdog S seconds of running, and runs on to its instruction
# limit, its summary saying the watchdog fired; one that shows frames, or
# --watchdog 0, never; --help names the option with its default.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files" -DOUT=dir -P watchdog.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/watchdog.c -R unix,vulkan ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
set(flags -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter
    -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix})
execute_process(COMMAND ${CC} ${flags} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${VKINC}
        ${OUT}/watchdog.c ${RT}/unix/unix.c ${RT}/unix/media.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm -pthread
        -o ${OUT}/watchdog
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the binary failed: ${err}")
endif()
set(failed "")
execute_process(COMMAND ${OUT}/watchdog --help OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT "${out}${err}" MATCHES "--watchdog S +after S seconds of running with no new frame, every guest thread's state, once [(]default 60; 0: never[)]")
    string(APPEND failed "\n  --help does not name --watchdog with its default:\n${out}${err}")
endif()
# CASE: name; arguments; dumps wanted (0 or 1)
foreach(case "livelock|--livelock;--watchdog;1|1" "frames|--watchdog;1|0" "off|--livelock;--watchdog;0|0")
    string(REPLACE "|" ";" parts "${case}")
    list(GET parts 0 name)
    list(GET parts -1 want)
    list(SUBLIST parts 1 -1 args)
    list(REMOVE_AT args -1)
    # about 2.5 s of running: 2500 turns of 1 ms
    execute_process(COMMAND ${OUT}/watchdog --no-gpu --insns 2500000 ${args} image
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    set(all "${out}${err}")
    string(REGEX MATCHALL "dump: the test machine's threads" dumps "${all}")
    list(LENGTH dumps n)
    set(fired 0)
    if(all MATCHES "run: the watchdog fired at frame 0: 1 s of running with no new frame [(]--watchdog[)], [0-9]+ instructions run meanwhile")
        set(fired 1)
    endif()
    set(said 0)
    if(all MATCHES "run: watchdog: 1 s of running with no new frame, at frame 0, [0-9]+ instructions run meanwhile; the guest's threads:")
        set(said 1)
    endif()
    if(NOT rc EQUAL 0 OR NOT n EQUAL want OR NOT fired EQUAL want OR NOT said EQUAL want OR NOT all MATCHES "run: summary")
        string(APPEND failed "\n  ${name}: exit ${rc}, ${n} dumps (wanted ${want}), summary line ${fired}, its first line ${said}:\n${all}")
    endif()
    message("${name}: ${n} dumps")
endforeach()
if(failed)
    message(FATAL_ERROR "the watchdog:${failed}")
endif()
