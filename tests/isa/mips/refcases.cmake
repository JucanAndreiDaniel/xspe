# SPDX-License-Identifier: GPL-3.0-or-later
# Build a host program that writes a test's data (SRCS, a list:
# tests/isa/mips/gtediff.c or cpudiff.c with the xps1emu sources they need,
# or psexe.c) with the host compiler CC, xps1emu's directory XPS1EMU on the
# include path and its GTE's exact paths (PSX_GTE_EXACT), and write what it
# prints for ARGS (a list) to OUT: the cases of mips_gtediff and
# mips_cpudiff, the disc's executable of mips_disc.
get_filename_component(dir ${OUT} DIRECTORY)
file(MAKE_DIRECTORY ${dir})
execute_process(COMMAND ${CC} -O1 -w -DPSX_GTE_EXACT -I${XPS1EMU} -o ${OUT}.gen ${SRCS}
    RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${SRCS} do not build against ${XPS1EMU}")
endif()
execute_process(COMMAND ${OUT}.gen ${ARGS} OUTPUT_FILE ${OUT} RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OUT}.gen failed")
endif()
