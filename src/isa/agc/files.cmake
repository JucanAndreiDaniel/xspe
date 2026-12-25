# SPDX-License-Identifier: GPL-3.0-or-later
# The Apollo Guidance Computer, Block II (src/isa/agc/README.md, package ISA.AGC).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
set(XSPE_ISEL_FAMILY_agc acc)
list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/package.lisp ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sem.lisp ${CMAKE_CURRENT_LIST_DIR}/exec.lisp ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
