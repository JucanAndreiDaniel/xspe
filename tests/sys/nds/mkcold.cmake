# SPDX-License-Identifier: GPL-3.0-or-later
# nds_cold_boot's images, made from this directory's assembly (nothing of a console's): the two BIOSes bios9.s
# (ARMv5TE) and bios7.s (ARMv4T) and the firmware firm.s, each its text section at the size of the console's.
# -DMC= -DOBJCOPY= -DSRC= -DOUT=: OUT/bios9.bin, OUT/bios7.bin, OUT/firm.bin.
cmake_minimum_required(VERSION 3.28)
function(run)
    execute_process(COMMAND ${ARGN} RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "${ARGN}: ${rc}\n${out}${err}")
    endif()
endfunction()
file(MAKE_DIRECTORY ${OUT})
foreach(p bios9:armv5te bios7:armv4t firm:armv4t)
    string(REPLACE ":" ";" p ${p})
    list(GET p 0 src)
    list(GET p 1 arch)
    run(${MC} --triple=${arch}-none-eabi -filetype=obj -o ${OUT}/${src}.o ${SRC}/${src}.s)
    run(${OBJCOPY} -O binary --only-section=.text ${OUT}/${src}.o ${OUT}/${src}.bin)
endforeach()
