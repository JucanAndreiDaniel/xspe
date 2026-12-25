# SPDX-License-Identifier: GPL-3.0-or-later
# The Atari ST's hardware around its MC68000 (src/sys/st/README.md): clocks and
# memory layout (sched.lisp), the YM2149's 48 kHz audio (audio.lisp), picture hashing (present.lisp), ST Shifter planar video
# (shifter.lisp), MC68901 MFP timers and vectored IRQs (mfp.lisp), the YM2149's bus
# places and ACIA stubs (ym2149.lisp), 24-bit bus map and bus errors (mem.lisp), GEMDOS .PRG/.TOS
# and TOS ROM loaders (prg.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/shifter.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mfp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ym2149.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/prg.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
