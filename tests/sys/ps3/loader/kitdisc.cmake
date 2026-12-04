# SPDX-License-Identifier: GPL-3.0-or-later
# Boot a real disc image in the emulator binary, headless and deterministic,
# for FRAMES flips at most, and require that it reaches its frame loop: at
# least MIN_FLIPS flips, no call of an unknown import or syscall and of no
# HLE function without a body. The frames are left in OUT/frames (PPM), the
# log in OUT/log.txt. An absent image is an error (configure checked it).
# cmake -DKIT=<binary> -DDISC=<image> -DOUT=<dir> -DFRAMES=N -DMIN_FLIPS=K -P kitdisc.cmake
if(NOT EXISTS "${DISC}")
    message(FATAL_ERROR "no disc image at ${DISC}")
endif()
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT}/frames ${OUT}/fs)
execute_process(COMMAND ${KIT} --headless --deterministic --frames ${FRAMES} --insns 4G
        --dump-frames ${OUT}/frames --fs-root ${OUT}/fs "${DISC}"
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 800)
file(WRITE ${OUT}/log.txt "${out}${err}")
string(REGEX MATCHALL "run: [^\n]*" summary "${out}")
string(REPLACE ";" "\n" summary "${summary}")
message("${summary}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the binary failed (${rc}); see ${OUT}/log.txt\n${err}")
endif()
string(REGEX MATCH "flips ([0-9]+)" m "${out}")
set(flips ${CMAKE_MATCH_1})
string(REGEX MATCH "todo calls ([0-9]+), unknown calls ([0-9]+)" m "${out}")
set(todo ${CMAKE_MATCH_1})
set(unknown ${CMAKE_MATCH_2})
if(NOT flips OR flips LESS MIN_FLIPS)
    message(FATAL_ERROR "FAIL: ${flips} flips, fewer than ${MIN_FLIPS}")
endif()
if(NOT todo EQUAL 0 OR NOT unknown EQUAL 0)
    message(FATAL_ERROR "FAIL: ${todo} calls of HLE functions without a body, ${unknown} of unknown imports")
endif()
message("PASS")
