# SPDX-License-Identifier: GPL-3.0-or-later
# Macintosh Quadra 800 hardware around its MC68040 (src/sys/mac/quadra800/README.md):
# clocks and memory layout (sched.lisp), picture hashing (present.lisp), DAFB video
# framebuffer and RAMDAC CLUT (dafb.lisp), dual 6522 VIA1/VIA2 timers and IRQs (via.lisp),
# 32-bit memory map and M68K bus callbacks (mem.lisp), ROM and flat binary loader
# (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/dafb.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/via.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
