# SPDX-License-Identifier: GPL-3.0-or-later
# The NEC PC-FX hardware around its V810 CPU (src/sys/pcfx/README.md):
# clocks and backing windows (sched.lisp), dual HuC6270 VDCs, HuC6261 VCE YUV
# compositor & HuC6272 KING/RAINBOW/SoundBox (vdc.lisp), picture hashing
# (present.lisp), 32-bit memory & I/O bus, ICU & programmable timer (mem.lisp),
# BIOS/ELF32/flat loader (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/vdc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
