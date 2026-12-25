# SPDX-License-Identifier: GPL-3.0-or-later
# The GBSM83 (the Game Boy's CPU), package ISA.GBSM83: its opcode table from gbdev's (gen/, tools/isagen/gbsm83.lisp,
# facts only), the semantics by mnemonic, the bus a machine defines again, the guest role.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defgbsm83.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/opcodes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp)
