# SPDX-License-Identifier: GPL-3.0-or-later
# An IA-PC high precision event timer (hpet.lisp): the main counter and three comparators. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/hpet.lisp)
