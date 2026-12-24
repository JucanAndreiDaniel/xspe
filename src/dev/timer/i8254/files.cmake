# SPDX-License-Identifier: GPL-3.0-or-later
# An Intel 8254 programmable interval timer (i8254.lisp): three counters on one input clock, their outputs read by time. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/i8254.lisp)
