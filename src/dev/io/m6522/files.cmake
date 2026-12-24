# SPDX-License-Identifier: GPL-3.0-or-later
# MOS 6522 Versatile Interface Adapter (m6522.lisp):
# multi-instance VIA struct with dual 8-bit I/O ports (ORA/ORB + DDRA/DDRB),
# 16-bit Timer 1 (one-shot & free-run) and Timer 2, CA1/CB1 edge latches,
# IFR/IER interrupt control and IRQ output line.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/m6522.lisp)
