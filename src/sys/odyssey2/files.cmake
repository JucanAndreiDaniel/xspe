# SPDX-License-Identifier: GPL-3.0-or-later
# Magnavox Odyssey 2 / Videopac G7000 (src/sys/odyssey2/README.md):
# clocks & memory map (sched.lisp), Intel 8244/8245 shift-register audio (audio.lisp),
# Intel 8244/8245 VDC 160x200 grid/char/sprite renderer (vdc.lisp), 8048 Harvard bus
# & P1/P2 port/keyboard wiring (mem.lisp), cartridge & BIOS loader (loader.lisp),
# picture hashing (present.lisp), and frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/vdc.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
