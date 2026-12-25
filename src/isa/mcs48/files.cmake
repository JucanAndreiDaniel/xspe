# SPDX-License-Identifier: GPL-3.0-or-later
# The Intel MCS-48 MCU family (8048/8049/8035/8039, src/isa/mcs48/README.md,
# package ISA.MCS48): state, Harvard bus callbacks, full opcode interpreter and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
