# SPDX-License-Identifier: GPL-3.0-or-later
# Galaxian-class Z80 arcade board (src/sys/galaxian/README.md):
# clocks & flat memory map (sched.lisp), AY-3-8910 + discrete 48 kHz audio mixer
# (audio.lisp), 224x256 starfield/tilemap/sprite/missile renderer (video.lisp),
# Z80 64 KiB memory map & I/O latches (mem.lisp), flat/GALX ROM loader
# (loader.lisp), picture hashing (present.lisp), and frame loop (loop.lisp).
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
