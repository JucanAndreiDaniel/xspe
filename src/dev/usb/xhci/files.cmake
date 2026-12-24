# SPDX-License-Identifier: GPL-3.0-or-later
# An xHCI USB host controller (xhci.lisp): its registers, root hub ports,
# command ring, event ring and interrupter, with no device on its ports, on
# the baseline device (src/dev/dev). No machine maps one yet: its tests
# (tests/dev/usb/xhci) load it themselves.
include(${CMAKE_CURRENT_LIST_DIR}/../core/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/xhci.lisp)
