# SPDX-License-Identifier: GPL-3.0-or-later
# The C64's hardware around its MOS 6510 (src/sys/c64/README.md): clocks and memory layout
# (sched.lisp), the SID's 48 kHz audio (audio.lisp), built-in fallback 8x8 screen-code font (font.lisp),
# picture hashing (present.lisp), CIA1 and CIA2 6526 (cia.lisp), VIC-II 6569 video and raster IRQ
# (vic.lisp), PLA banking and 6502 bus callbacks (mem.lisp), PRG and ROM loaders (prg.lisp), and reset /
# run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/font.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/cia.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/prg.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
