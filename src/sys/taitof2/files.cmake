# SPDX-License-Identifier: GPL-3.0-or-later
# Taito F2 dual-CPU arcade board (src/sys/taitof2/README.md):
# clocks & flat memory layout (sched.lisp), YM2610 OPNB 48 kHz stereo mixer
# (audio.lisp), Z80 sound subsystem & TC0140SYT/YM2610 bus (z80bus.lisp),
# TC0100SCN + TC0200OBJ 320x224 renderer (video.lisp), 68000 24-bit memory map
# & JAMMA inputs (mem.lisp), P-ROM / TF2! bundle loader (loader.lisp),
# picture hashing (present.lisp), and dual-CPU frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/z80bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/video.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
