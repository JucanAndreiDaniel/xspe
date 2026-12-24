# SPDX-License-Identifier: GPL-3.0-or-later
# The N-Gage hardware and Symbian OS 6.1 HLE around its ARMv4T CPU (src/sys/ngage/README.md):
# clocks and memory layout (sched.lisp), LCD/keypad/audio MMIO (hw.lisp), 176x208 picture hashing
# (present.lisp), 32-bit bus and a32 bus hooks (bus.lisp), Symbian's hooks on this machine
# (symbhw.lisp, src/os/symbian), Symbian E32 / ARM ELF32 loader (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/hw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/symbhw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
