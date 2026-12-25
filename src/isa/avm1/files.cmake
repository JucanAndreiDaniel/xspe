# SPDX-License-Identifier: GPL-3.0-or-later
# ActionScript 1/2 (AVM1, src/isa/avm1/README.md): guest bytecode of SWF 3..8+.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/optab.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defavm1.lisp
    ${CMAKE_CURRENT_LIST_DIR}/stack.lisp
    ${CMAKE_CURRENT_LIST_DIR}/arith.lisp
    ${CMAKE_CURRENT_LIST_DIR}/flow.lisp
    ${CMAKE_CURRENT_LIST_DIR}/object.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
