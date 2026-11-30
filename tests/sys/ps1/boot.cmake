# SPDX-License-Identifier: GPL-3.0-or-later
# Boot a PS1 disc in the emulator binary with the HLE BIOS, headless,
# deterministic and without a presenter, for FRAMES frames, printing the hash
# of the displayed picture every EVERY frames; the hash lines and the
# summary's counts are compared with EXPECTED (tests/goldcmp.cmake;
# -DACCEPT=ON writes it). The log is left in OUT/log.txt. Prints "SKIP: ..."
# when the image is absent.
# With -DPAD=<file> pad 0 follows that pad script (docs/run.md).
# cmake -DKIT=... -DDISC=... -DEXPECTED=... -DOUT=... -DFRAMES=N -DEVERY=K [-DPAD=...] -P boot.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../../goldcmp.cmake)
if(NOT EXISTS "${DISC}")
    message("SKIP: no disc image at ${DISC}")
    return()
endif()
file(MAKE_DIRECTORY ${OUT})
set(pad)
if(PAD)
    set(pad --pad-script ${PAD})
endif()
execute_process(COMMAND ${KIT} --no-gpu --deterministic --frames ${FRAMES} --frame-hash ${EVERY} ${pad} "${DISC}"
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 500)
file(WRITE ${OUT}/log.txt "${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the binary failed (${rc}); see ${OUT}/log.txt\n${err}")
endif()
# the frames' hashes and the run's counts (not its real time)
string(REGEX MATCHALL "(frame [0-9]+ hash [^\n]*|run: instructions [^\n]*|run: bios calls [^\n]*)" lines "${out}")
string(REPLACE ";" "\n" lines "${lines}")
golden_check("${lines}\n" "${EXPECTED}")
