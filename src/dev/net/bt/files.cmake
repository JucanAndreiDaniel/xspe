# SPDX-License-Identifier: GPL-3.0-or-later
# A Bluetooth controller on the HCI UART transport (H4): commands answered
# with Command Complete and Command Status events, no radio (hci.lisp), and
# the chips that derive from it (bcm.lisp: Broadcom's BCM4356A3, the
# Switch's). On a serial line (src/dev/io/serial).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hci.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/bcm.lisp)
