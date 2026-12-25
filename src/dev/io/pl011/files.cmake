# SPDX-License-Identifier: GPL-3.0-or-later
# ARM PrimeCell PL011 UART.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/pl011.lisp)
