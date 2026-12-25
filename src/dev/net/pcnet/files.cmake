# SPDX-License-Identifier: GPL-3.0-or-later
# AMD Am79C970A PCnet-PCI II Ethernet controller (src/dev/net/pcnet/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/pcnet.lisp)
