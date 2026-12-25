# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 82540EM / 8254x Gigabit Ethernet controller (src/dev/net/e1000/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/e1000.lisp)
