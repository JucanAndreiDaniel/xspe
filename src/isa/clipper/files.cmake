# SPDX-License-Identifier: GPL-3.0-or-later
# The CLIPPER C100/C300/C400 (src/isa/clipper/README.md, package ISA.CLIPPER).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/package.lisp ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mmu.lisp ${CMAKE_CURRENT_LIST_DIR}/ops.lisp ${CMAKE_CURRENT_LIST_DIR}/sem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp ${CMAKE_CURRENT_LIST_DIR}/sys.lisp ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
