# SPDX-License-Identifier: GPL-3.0-or-later
# NVIDIA Maxwell (SM53) shaders (docs/a64-from-sail.md, src/isa/sm53/README.md):
# the encodings from ScarletNX's Sail and decode file (gen/, tools/sailscaf),
# hand-written semantics for a few instructions, and the guest role (exec).
# gen/stubs.lisp is not loaded: it is the scaffold the semantics are copied from.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defsm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/int.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ldst.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp)
