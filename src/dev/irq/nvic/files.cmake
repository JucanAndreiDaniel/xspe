# SPDX-License-Identifier: GPL-3.0-or-later
# ARMv7-M / ARMv8-M Nested Vectored Interrupt Controller, SCB and SysTick (nvic.lisp).
# A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/nvic.lisp)
