# SPDX-License-Identifier: GPL-3.0-or-later
# The PS1's BIOS, high-level emulated (src/os/ps1/README.md), over the PS1's hardware (src/sys/ps1).
include(${CMAKE_CURRENT_LIST_DIR}/../files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/decl.lisp
    ${CMAKE_CURRENT_LIST_DIR}/kernel.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libc.lisp
    ${XSPE_PS1_FONT_LISP}
    ${CMAKE_CURRENT_LIST_DIR}/kanji.lisp
    ${CMAKE_CURRENT_LIST_DIR}/files.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/calls.lisp)
