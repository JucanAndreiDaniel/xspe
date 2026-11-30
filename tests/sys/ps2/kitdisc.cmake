# SPDX-License-Identifier: GPL-3.0-or-later
# The emulator binary boots a PS2 disc headless (no presenter: the GS draws
# in software either way) and deterministic for FRAMES vertical blanks,
# saying each new picture's hash; EXPECTED lists "frames N" (and an
# optional "pad FILE" script, relative to this directory), then hashes that
# must all appear among the pictures, one a line ('#' comments).
# cmake -DKIT=... -DDISC=... -DEXPECTED=... -DOUT=... -P kitdisc.cmake
file(MAKE_DIRECTORY ${OUT})
file(STRINGS ${EXPECTED} lines)
set(frames 600)
set(hashes)
set(pad)
foreach(l ${lines})
    if(l MATCHES "^frames ([0-9]+)")
        set(frames ${CMAKE_MATCH_1})
    elseif(l MATCHES "^pad (.+)")
        get_filename_component(dir ${EXPECTED} DIRECTORY)
        set(pad --pad-script ${dir}/${CMAKE_MATCH_1})
    elseif(l MATCHES "^([0-9A-F]+)")
        list(APPEND hashes ${CMAKE_MATCH_1})
    endif()
endforeach()
execute_process(COMMAND ${KIT} --no-gpu --deterministic --frames ${frames} --frame-hashes ${pad} ${DISC}
    OUTPUT_FILE ${OUT}/log.txt ERROR_FILE ${OUT}/err.txt RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the binary exited with ${rc}: ${OUT}/log.txt")
endif()
file(READ ${OUT}/log.txt log)
foreach(h ${hashes})
    string(FIND "${log}" "hash ${h}" at)
    if(at EQUAL -1)
        message(FATAL_ERROR "no picture with hash ${h} in ${frames} frames: ${OUT}/log.txt")
    endif()
endforeach()
string(REGEX MATCH "run: [^\n]*todo calls [0-9]+, unknown calls [0-9]+" calls "${log}")
message(STATUS "${calls}")
if(NOT calls MATCHES "todo calls 0, unknown calls 0")
    message(FATAL_ERROR "syscalls without HLE were called: ${OUT}/log.txt")
endif()
