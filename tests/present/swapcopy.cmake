# SPDX-License-Identifier: GPL-3.0-or-later
# swapcopy.c, the presenter's swap_copy against its byte-by-byte reference, built with the C compiler and the
# warnings of the kit.
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CC} -std=c99 -O2 -ffp-contract=off -Wall -Wextra -Werror -I${RT}/vulkan ${T}/swapcopy.c
        -o ${OUT}/swapcopy
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "swapcopy.c: ${err}")
endif()
execute_process(COMMAND ${OUT}/swapcopy OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0 OR NOT out STREQUAL "swap_copy ok\n")
    message(FATAL_ERROR "swapcopy (${rc}): ${out} ${err}")
endif()
