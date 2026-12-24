# SPDX-License-Identifier: GPL-3.0-or-later
# The Atari 2600's hardware around its 6507 (src/sys/a2600/README.md): the clock
# (sched.lisp), the cartridge and its boards (cart.lisp), the 6532 RIOT with its
# RAM, ports and timer (riot.lisp), the TIA with its line, WSYNC and the input
# ports (tia.lisp), the memory map and the 6502 bus's cycles (mem.lisp) and the
# run loop (loop.lisp). Each file is loaded after those it calls.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/cart.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/riot.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pal.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/tia.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
