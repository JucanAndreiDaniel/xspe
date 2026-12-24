# SPDX-License-Identifier: GPL-3.0-or-later
# CPS-1 dual-CPU arcade board (src/sys/cps1/README.md):
# clocks & flat memory layout (sched.lisp), YM2151 + MSM6295 48 kHz stereo mixer
# (audio.lisp), Z80 sound subsystem & bus callbacks (z80bus.lisp), CPS-A/B 384x224
# Scroll1/2/3 & OBJ renderer (ppu.lisp), 68000 24-bit memory map & JAMMA I/O
# (mem.lisp), CPS1 bundle / P-ROM loader (loader.lisp), picture hashing
# (present.lisp), and dual-CPU frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/z80bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ppu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
