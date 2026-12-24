# SPDX-License-Identifier: GPL-3.0-or-later
# TI-99/4A home computer (src/sys/ti99/README.md):
# clocks & memory map (sched.lisp), SN76489 + TMS5220 48 kHz mixer (audio.lisp),
# TMS9900 memory/CRU bus & TMS9918A/TMS9901 wiring (mem.lisp), flat / TI99 loader
# (loader.lisp), 256x192 picture hash (present.lisp), and frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
