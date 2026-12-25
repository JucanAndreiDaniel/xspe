# SPDX-License-Identifier: GPL-3.0-or-later
# RISC-V Advanced Interrupt Architecture: APLIC (aplic.lisp) and IMSIC (imsic.lisp).
# A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/imsic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/aplic.lisp)
