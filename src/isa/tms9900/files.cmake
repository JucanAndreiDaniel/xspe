# SPDX-License-Identifier: GPL-3.0-or-later
# The Texas Instruments TMS9900 16-bit CPU (src/isa/tms9900/README.md,
# package ISA.TMS9900): workspace-register state, memory/CRU bus callbacks,
# full Formats I-IX interpreter and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mmu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sys.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
