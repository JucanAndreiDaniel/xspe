# SPDX-License-Identifier: GPL-3.0-or-later
# FM Towns Marty machine (src/sys/towns): IA-32 system-level CPU, memory map, CRTC/VRAM/sprites,
# I/O ports (timers, PIC, PIT, joypads, YM2612/RF5C68, CD-ROM), the hooks of its DOS services (doshw.lisp,
# src/os/townsos) and loader.
include(${CMAKE_CURRENT_LIST_DIR}/../../dev/audio/rf5c68/files.cmake)
set(XSPE_TOWNS
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/audio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/video.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/hw.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/doshw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
list(APPEND XSPE_LISP ${XSPE_TOWNS})
