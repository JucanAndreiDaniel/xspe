# SPDX-License-Identifier: GPL-3.0-or-later
# Apple II / II+ hardware around its MOS 6502 CPU (src/sys/apple2/README.md):
# NTSC timing & flat memory layout (sched.lisp), C030h 1-bit speaker audio
# (audio.lisp), 280x192 Text/Lo-Res/Hi-Res/Mixed video renderer (video.lisp),
# soft-switches, Language Card & 6502 bus hooks (mem.lisp), binary/ROM loader
# (loader.lisp), picture hashing (present.lisp), and frame loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/video.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
