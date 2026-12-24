# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 8255A Programmable Peripheral Interface (i8255.lisp):
# Ports A, B and C (high/low nibbles) with Mode 0 direction control and
# Control Word Bit Set/Reset (BSR) on Port C.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/i8255.lisp)
