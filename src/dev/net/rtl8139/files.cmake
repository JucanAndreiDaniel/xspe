# SPDX-License-Identifier: GPL-3.0-or-later
# Realtek RTL8139 Fast Ethernet controller (src/dev/net/rtl8139/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/rtl8139.lisp)
