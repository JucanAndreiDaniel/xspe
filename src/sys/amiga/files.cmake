# SPDX-License-Identifier: GPL-3.0-or-later
# The Amiga 500 (OCS) hardware around its 68000 CPU (src/sys/amiga/README.md):
# clocks and memory layout (sched.lisp), CIA-A/CIA-B 8520 timers (cia.lisp), OCS custom chips
# (Agnus Copper/Blitter, Denise bitplanes, Paula interrupts: custom.lisp), picture hashing
# (present.lisp), 24-bit memory map and m68k bus hooks (bus.lisp), AmigaDOS Hunk/ROM loader
# (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/cia.lisp
    ${CMAKE_CURRENT_LIST_DIR}/custom.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
