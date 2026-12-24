# SPDX-License-Identifier: GPL-3.0-or-later
# A National Semiconductor 16550 UART (uart.lisp): its registers, transmit to the console, no receive line yet. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/uart.lisp)
