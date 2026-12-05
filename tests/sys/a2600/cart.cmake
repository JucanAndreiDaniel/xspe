# SPDX-License-Identifier: GPL-3.0-or-later
# a2600_cart: the kit boots a cartridge (an image the user has, never in git) and
# runs FRAMES frames with no presenter. Passes when the run ends with its summary;
# prints only the run's own lines (no byte of the image). -DKIT= -DCART= -DFRAMES=
if(NOT EXISTS "${CART}")
    message(FATAL_ERROR "no cartridge image at ${CART}")
endif()
execute_process(COMMAND ${KIT} --no-gpu --deterministic --log 1 --frames ${FRAMES} "${CART}"
    OUTPUT_VARIABLE out ERROR_VARIABLE out RESULT_VARIABLE rc)
string(REGEX MATCHALL "run: [^\n]*" lines "${out}")
foreach(l ${lines})
    message("${l}")
endforeach()
if(NOT rc EQUAL 0 OR NOT out MATCHES "run: instructions [0-9]+")
    message(FATAL_ERROR "a2600_cart: the run did not end with its summary (exit ${rc})")
endif()
