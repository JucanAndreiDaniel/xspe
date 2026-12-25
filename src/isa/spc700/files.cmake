# SPDX-License-Identifier: GPL-3.0-or-later
# The Sony SPC700 8-bit audio CPU (src/isa/spc700/README.md, package ISA.SPC700):
# state, 16-bit bus interface, ALU/bit/16-bit YA helpers, full 256-opcode interpreter and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/alu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
