# SPDX-License-Identifier: GPL-3.0-or-later
# An EHCI USB 2.0 host controller (ehci.lisp): its registers, root hub ports,
# microframes, periodic and asynchronous schedules, with no device on its
# ports, on the baseline device (src/dev/dev). No machine maps one yet: its
# tests (tests/dev/usb/ehci) load it themselves.
include(${CMAKE_CURRENT_LIST_DIR}/../core/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ehci.lisp)
