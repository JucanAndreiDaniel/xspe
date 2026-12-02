# SPDX-License-Identifier: GPL-3.0-or-later
# AArch32's A32, T32 and T16 at EL0 (docs/a32-from-sail.md, src/isa/a32/README.md): the encodings from
# sail-arm's instrs32.sail (gen/, tools/sailscaf --arm32), the semantics by hand, and the guest role (exec).
# gen/stubs.lisp is not loaded: it is the scaffold the semantics are copied from.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defa.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/shift.lisp
    ${CMAKE_CURRENT_LIST_DIR}/int.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mul.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ldst.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ldm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/branch.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sys.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sat.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ext.lisp
    ${CMAKE_CURRENT_LIST_DIR}/thumb-int.lisp
    ${CMAKE_CURRENT_LIST_DIR}/thumb-media.lisp
    ${CMAKE_CURRENT_LIST_DIR}/thumb-ldst.lisp
    ${CMAKE_CURRENT_LIST_DIR}/thumb-branch.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
)
