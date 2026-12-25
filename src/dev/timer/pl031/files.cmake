# SPDX-License-Identifier: GPL-3.0-or-later
# ARM PrimeCell PL031 Real Time Clock (pl031.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/pl031.lisp)
