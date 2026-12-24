# SPDX-License-Identifier: GPL-3.0-or-later
# CAVE 1st-Generation arcade board (src/sys/cave/README.md):
# clocks & flat memory layout (sched.lisp), MSM6295 48 kHz output (audio.lisp),
# 320x240 tilemap & 256-sprite renderer (video.lisp), 68000 memory map &
# JAMMA inputs (mem.lisp), flat / CAVE bundle loader (loader.lisp), picture hash
# (present.lisp), and deterministic frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/video.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
