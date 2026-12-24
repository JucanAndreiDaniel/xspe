# SPDX-License-Identifier: GPL-3.0-or-later
# Sinclair ZX Spectrum 48K hardware around its Zilog Z80 CPU (src/sys/zxspec/README.md):
# PAL 3.5 MHz clocks & memory layout (sched.lisp), ULA 320x240 scanline video &
# 1-bit EAR beeper audio (ula.lisp), 64 KiB memory map, port FEh keyboard/border &
# Kempston joystick (mem.lisp), .sna snapshot & ROM loader (loader.lisp), picture
# hashing (present.lisp), and 50 Hz PAL frame/IRQ loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ula.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
