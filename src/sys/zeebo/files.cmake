# SPDX-License-Identifier: GPL-3.0-or-later
# Zeebo machine (src/sys/zeebo): ARM11 CPU, SDRAM/VRAM/MMIO bus, MDP display, gamepad/timer/IRQ/audio,
# Adreno 130 GLES 1.x stubs, BREW's hooks on this machine (brewhw.lisp, src/os/brew), and BREW .MOD / ARM ELF32 loader.
set(XSPE_ZEEBO
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/hw.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/brewhw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
list(APPEND XSPE_LISP ${XSPE_ZEEBO})
