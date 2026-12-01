# SPDX-License-Identifier: GPL-3.0-or-later
# Build SRC (tests/core/fltdiff.c, tests/isa/x86/fpdiff.c) with the host compiler CC and the flags FLAGS
# (strict IEEE semantics: the rounding mode and the exceptions observed, no
# contraction) and write what it prints for ARGS (a list) to OUT: the cases
# of core_fltdiff and lower_fltdiff, of x86_fpdiff.
get_filename_component(dir ${OUT} DIRECTORY)
file(MAKE_DIRECTORY ${dir})
execute_process(COMMAND ${CC} -O1 ${FLAGS} -o ${OUT}.gen ${SRC} -lm RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${SRC} does not build")
endif()
execute_process(COMMAND ${OUT}.gen ${ARGS} OUTPUT_FILE ${OUT} RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OUT}.gen failed")
endif()
