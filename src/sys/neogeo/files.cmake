# SPDX-License-Identifier: GPL-3.0-or-later
# The Neo Geo's hardware around its 68000 and Z80 (src/sys/neogeo/README.md): clocks and memory
# layout (sched.lisp), cartridge / .neo loader (cart.lisp), picture hashing (present.lisp), LSPC2
# video and palette RAM (lspc.lisp), YM2610 sound (audio.lisp), Z80 sound subsystem (z80bus.lisp), 68000 memory map and I/O
# (mem.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cart.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/lspc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/z80bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
