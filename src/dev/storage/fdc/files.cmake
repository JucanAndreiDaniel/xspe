# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 82077AA / NEC uPD765 Floppy Disk Controller.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/fdc.lisp)
