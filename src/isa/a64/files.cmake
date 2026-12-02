# SPDX-License-Identifier: GPL-3.0-or-later
# AArch64 A64 at EL0 (docs/a64-from-sail.md, src/isa/a64/README.md): the
# encodings from ScarletNX's a64.sail (gen/, tools/sailscaf --a64), the
# integer data-processing group by hand, and the guest role (exec).
# gen/stubs.lisp is not loaded: it is the scaffold the semantics are copied from.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defa.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/int.lisp
    ${CMAKE_CURRENT_LIST_DIR}/move.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cond.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mul.lisp
    ${CMAKE_CURRENT_LIST_DIR}/branch.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ldst.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sys.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp)
