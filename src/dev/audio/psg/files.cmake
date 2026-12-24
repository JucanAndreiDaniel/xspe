# SPDX-License-Identifier: GPL-3.0-or-later
# The Game Boy's four sound channels (psg.lisp): the two squares (the first with its sweep), the wave channel and
# the noise channel, their length counters, envelopes and frame sequencer steps, behind the registers NR10-NR52.
# The Game Boy's APU and the GBA's sound make them (their XSPE_MACHINE_BASE); each machine keeps its clock, its
# register map's place, its mixer and, on the GBA, the DMA FIFOs.
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/psg.lisp)
