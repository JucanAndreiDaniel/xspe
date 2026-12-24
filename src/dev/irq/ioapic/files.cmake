# SPDX-License-Identifier: GPL-3.0-or-later
# An Intel I/O APIC (ioapic.lisp): 24 redirection entries, messages to the local APIC. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ioapic.lisp)
