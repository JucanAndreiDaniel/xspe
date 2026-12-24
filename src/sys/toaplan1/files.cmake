# SPDX-License-Identifier: GPL-3.0-or-later
# Toaplan 1 arcade board (src/sys/toaplan1/README.md):
# clocks & flat memory map (sched.lisp), YM3812 48 kHz mono output (audio.lisp),
# Z80 sound CPU: shared RAM, inputs and YM3812 ports (z80bus.lisp), 320x240 4-layer tilemap &
# 128-sprite renderer (video.lisp), 68000 memory map & JAMMA inputs (mem.lisp),
# flat / TP1! bundle loader (loader.lisp), picture hash (present.lisp), and loop (loop.lisp).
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
