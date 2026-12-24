# SPDX-License-Identifier: GPL-3.0-or-later
# The PC Engine / TurboGrafx-16 hardware around its HuC6280 CPU (src/sys/pce/README.md):
# clocks and memory layout (sched.lisp), HuC6270 VDC & HuC6260 VCE video (vdc.lisp),
# picture hashing (present.lisp), 21-bit memory map and hardware I/O page (bus.lisp),
# .pce HuCard loader (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/vdc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
