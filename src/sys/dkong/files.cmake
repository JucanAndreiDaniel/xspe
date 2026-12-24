# SPDX-License-Identifier: GPL-3.0-or-later
# TKG4 dual-CPU arcade board (src/sys/dkong/README.md):
# clocks & flat memory map (sched.lisp), 48 kHz DAC/discrete audio mixer (audio.lisp),
# Intel 8035 MCS-48 sound MCU subsystem (sound.lisp), 224x256 tilemap/sprite/PROM
# renderer (video.lisp), Z80 memory map & i8255A PPI (mem.lisp), flat/DKG4 ROM loader
# (loader.lisp), picture hashing (present.lisp), and dual-CPU frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/sound.lisp
    ${CMAKE_CURRENT_LIST_DIR}/video.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
