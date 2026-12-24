# SPDX-License-Identifier: GPL-3.0-or-later
# An Intel 8259A programmable interrupt controller (i8259.lisp): one chip; a machine cascades two (the PC's master and slave) itself. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/i8259.lisp)
