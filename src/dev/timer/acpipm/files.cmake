# SPDX-License-Identifier: GPL-3.0-or-later
# The ACPI fixed hardware of a PC's PM block (acpipm.lisp): PM1 status, enable and control, the PM timer, GPE0. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/acpipm.lisp)
