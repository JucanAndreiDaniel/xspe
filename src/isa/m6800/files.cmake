# SPDX-License-Identifier: GPL-3.0-or-later
# The Motorola MC6800 / MC6801 / MC6803 CPU (src/isa/m6800/README.md, package ISA.M6800):
# state, bus interface, ALU/stack/branch helpers, interpreter and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/alu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sys.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
