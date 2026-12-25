# SPDX-License-Identifier: GPL-3.0-or-later
# RISC-V Core-Local Interruptor (clint.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/clint.lisp)
