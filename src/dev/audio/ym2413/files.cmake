# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha YM2413 (OPLL) 9-channel 2-operator FM + 5-channel rhythm synthesizer (package DEV.AUDIO.YM2413).
include(${CMAKE_CURRENT_LIST_DIR}/../fm/files.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ym2413.lisp)
