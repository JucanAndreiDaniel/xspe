# SPDX-License-Identifier: GPL-3.0-or-later
# The Parallax Propeller 1 (src/isa/prop1/README.md, package ISA.PROP1): enc.lisp, its rows checked against [P1MAN].
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/package.lisp ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sem.lisp ${CMAKE_CURRENT_LIST_DIR}/ops.lisp ${CMAKE_CURRENT_LIST_DIR}/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
