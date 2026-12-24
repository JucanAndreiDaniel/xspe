# SPDX-License-Identifier: GPL-3.0-or-later
# A Motorola MC146818 real-time clock with its CMOS RAM (rtc.lisp), as PC chipsets have it: 128 bytes and an extended bank of 128 more. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/rtc.lisp)
