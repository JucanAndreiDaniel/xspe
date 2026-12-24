# SPDX-License-Identifier: GPL-3.0-or-later
# Amstrad CPC hardware around its Zilog Z80 CPU (src/sys/cpc/README.md):
# clocks & 128 KiB RAM/ROM flat layout (sched.lisp), AY-3-8910 48 kHz audio
# (audio.lisp), Gate Array palette/banking/IRQ & 640x200 renderer (ga.lisp),
# memory banking & Z80 high-byte I/O decode (mem.lisp), .sna snapshot & binary
# loader (loader.lisp), picture hashing (present.lisp), and PAL run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ga.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp)
