# SPDX-License-Identifier: GPL-3.0-or-later
# Intel Universal Host Controller Interface (UHCI USB 1.1) (src/dev/usb/uhci/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/uhci.lisp)
