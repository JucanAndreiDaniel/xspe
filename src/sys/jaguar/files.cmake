# SPDX-License-Identifier: GPL-3.0-or-later
# Atari Jaguar hardware around its MC68000 host CPU (src/sys/jaguar/README.md):
# clocks & 24-bit memory layout (sched.lisp), Jerry timers/joypad/DSP refusal (jerry.lisp),
# Tom video/Object Processor/CRY16/RGB16/Blitter/GPU refusal (tom.lisp), 24-bit bus &
# m68k hooks (bus.lisp), 320x240 picture hashing (present.lisp), Cartridge/ABS/ROM loader
# (loader.lisp), and NTSC scanline / VI IRQ run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/jerry.lisp
    ${CMAKE_CURRENT_LIST_DIR}/tom.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
