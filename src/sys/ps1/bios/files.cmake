# SPDX-License-Identifier: GPL-3.0-or-later
# The PS1's BIOS, high-level emulated (src/sys/ps1/README.md, "The HLE BIOS").
list(APPEND LPS3_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/kernel.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/files.lisp
    ${CMAKE_CURRENT_LIST_DIR}/calls.lisp)
