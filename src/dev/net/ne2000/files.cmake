# SPDX-License-Identifier: GPL-3.0-or-later
# National Semiconductor DP8390 / NE2000 Ethernet NIC (src/dev/net/ne2000/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ne2000.lisp)
