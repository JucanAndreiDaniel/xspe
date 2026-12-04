# SPDX-License-Identifier: GPL-3.0-or-later
# n64_rom: the kit boots a cartridge (ROM, a local image, never in git) and
# runs FRAMES fields with no presenter. Passes when the run ends with its
# summary; prints only the run's own lines (no byte of the image).
# -DKIT= -DROM= -DFRAMES=
if(NOT EXISTS "${ROM}")
    message(FATAL_ERROR "no ROM image at ${ROM}")
endif()
execute_process(COMMAND ${KIT} --no-gpu --deterministic --log 1 --frames ${FRAMES} "${ROM}"
    OUTPUT_VARIABLE out ERROR_VARIABLE out RESULT_VARIABLE rc)
string(REGEX MATCHALL "run: [^\n]*" lines "${out}")
foreach(l ${lines})
    message("${l}")
endforeach()
if(NOT rc EQUAL 0 OR NOT out MATCHES "run: instructions [0-9]+")
    message(FATAL_ERROR "n64_rom: the run did not end with its summary (exit ${rc})")
endif()
