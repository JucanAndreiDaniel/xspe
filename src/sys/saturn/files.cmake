# SPDX-License-Identifier: GPL-3.0-or-later
# The Saturn hardware around its dual SH-2 CPUs (src/sys/saturn/README.md):
# clocks and CPU state (sched.lisp), SCU and SMPC (scu.lisp), VDP1/VDP2 video (vdp.lisp),
# picture hashing (present.lisp), memory map and SH7604 on-chip peripherals (bus.lisp),
# binary/ELF loader (loader.lisp), and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/scu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vdp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
