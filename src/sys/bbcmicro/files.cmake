# SPDX-License-Identifier: GPL-3.0-or-later
# BBC Micro Model B hardware around its MOS 6502 CPU (src/sys/bbcmicro/README.md):
# PAL 2 MHz timing & memory layout (sched.lisp), SN76489 48 kHz audio (audio.lisp),
# Video ULA palette & 640x256 renderer (vula.lisp), SHEILA I/O, dual 6522 VIAs,
# sideways ROM & 6502 bus hooks (mem.lisp), binary/ROM loader (loader.lisp),
# picture hashing (present.lisp), and PAL scanline loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vula.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
