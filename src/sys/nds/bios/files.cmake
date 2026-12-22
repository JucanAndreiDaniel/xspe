# SPDX-License-Identifier: GPL-3.0-or-later
# The DS's two BIOSes answered by xspe (src/sys/nds/machine.cmake's XSPE_MACHINE_SERVICE_AREAS): the interrupt's entry and return and
# the software interrupts, at the BIOS's addresses. The machine (src/sys/nds) calls its hooks (bios-call,
# bios-reset, bios-say-summary, sched.lisp), which without it say that no BIOS is there.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/bios7tab.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bios7.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bios.lisp)
