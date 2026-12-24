# SPDX-License-Identifier: GPL-3.0-or-later
# MSX1 hardware around its Zilog Z80 CPU (src/sys/msx1/README.md):
# clocks & flat memory map (sched.lisp), AY-3-8910 + PPI beeper 48 kHz audio
# (audio.lisp), primary slot banking & Z80 I/O ports (mem.lisp), cartridge &
# BIOS ROM loader (cart.lisp), 256x192 picture hashing (present.lisp), and
# NTSC scanline / VBlank IRQ run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cart.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
