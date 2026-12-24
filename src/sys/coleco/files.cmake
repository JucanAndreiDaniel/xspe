# SPDX-License-Identifier: GPL-3.0-or-later
# ColecoVision hardware around its Zilog Z80 CPU (src/sys/coleco/README.md):
# NTSC clocks & memory regions (sched.lisp), SN76489 48 kHz audio (audio.lisp),
# memory map, controller mux & Z80 bus hooks (mem.lisp), cartridge & BIOS loader
# (cart.lisp), 256x192 picture hashing (present.lisp), and VBlank NMI loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cart.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
