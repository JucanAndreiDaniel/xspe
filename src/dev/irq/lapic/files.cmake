# SPDX-License-Identifier: GPL-3.0-or-later
# An Intel local APIC in xAPIC mode (lapic.lisp): its registers, IRR, ISR and TMR, the timer, LINT0 and LINT1. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/lapic.lisp)
