# SPDX-License-Identifier: GPL-3.0-or-later
# Texas Instruments TMS5220 LPC-10 speech synthesizer (package DEV.AUDIO.TMS5220).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/tms5220.lisp)
