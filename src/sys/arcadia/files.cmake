# SPDX-License-Identifier: GPL-3.0-or-later
# Emerson Arcadia 2001 (src/sys/arcadia/README.md):
# clocks & memory regions (sched.lisp), Signetics 2637 UVI 3-ch audio (audio.lisp),
# 2637 UVI 128x208 tile/UDG/sprite renderer (uvi.lisp), S2650 memory map & I/O
# (mem.lisp), cartridge ROM loader (loader.lisp), picture hash (present.lisp),
# and frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/uvi.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
