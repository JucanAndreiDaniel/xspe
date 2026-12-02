# SPDX-License-Identifier: GPL-3.0-or-later
# NVIDIA Ampere (SM86) shaders (docs/a64-from-sail.md, src/isa/sm86/README.md):
# the encodings from ScarletNX's Sail and decode file (gen/, tools/sailscaf),
# one warp's state and the guest role (exec). No semantics yet: gen/stubs.lisp
# (not loaded) is the scaffold they are written from.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defsm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp)
