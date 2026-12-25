# SPDX-License-Identifier: GPL-3.0-or-later
# Uxn, the stack machine of the Varvara computer (src/isa/uxn/README.md,
# package ISA.UXN): one model, the 256 opcodes of [UXNTAL7].
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
set(xspe_uxn_d ${CMAKE_CURRENT_LIST_DIR})
set(XSPE_UXN_FILES ${xspe_uxn_d}/package.lisp ${xspe_uxn_d}/state.lisp ${xspe_uxn_d}/sem.lisp
    ${xspe_uxn_d}/exec.lisp ${xspe_uxn_d}/asm.lisp)
list(APPEND XSPE_LISP ${XSPE_UXN_FILES})
