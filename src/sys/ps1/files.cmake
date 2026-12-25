# SPDX-License-Identifier: GPL-3.0-or-later
# The PS1's hardware around its CPU (src/isa/mips, the R3000A) and GPU
# (src/isa/psxgpu): the clock and interrupts, the disc, the devices, the
# memory map, the picture (src/sys/ps1/README.md).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/sched/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${XSPE_CORE_UNIT}
    ${XSPE_CORE_UNIT_WINDOWS}
    ${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ps1unit.lisp
    ${CMAKE_CURRENT_LIST_DIR}/disc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rcnt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dma.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cdrom.lisp
    ${CMAKE_CURRENT_LIST_DIR}/card.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mdec.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ps1runs.lisp)
