# SPDX-License-Identifier: GPL-3.0-or-later
# ARM PrimeCell PL190 Vectored Interrupt Controller (pl190.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/pl190.lisp)
