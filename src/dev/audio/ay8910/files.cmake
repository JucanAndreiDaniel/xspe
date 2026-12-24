# SPDX-License-Identifier: GPL-3.0-or-later
# General Instrument AY-3-8910 / Yamaha YM2149 Programmable Sound Generator (ay8910.lisp):
# 3x 12-bit tone channels, 5-bit noise generator (17-bit LFSR), 16-bit envelope
# generator (all 10 shapes), 4-bit logarithmic amplitude DAC, and dual 8-bit I/O ports A & B.
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ay8910.lisp)
