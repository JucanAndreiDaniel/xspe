# SPDX-License-Identifier: GPL-3.0-or-later
# The Signetics 2650 8-bit CPU (src/isa/s2650/README.md, package ISA.S2650):
# banked registers, PSU/PSL status, 8-level return stack, 15-bit paged PC,
# full opcode decoder/executor and compile-time assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
