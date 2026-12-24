# SPDX-License-Identifier: GPL-3.0-or-later
# Namco 3-voice 4-bit wavetable sound generator (src/dev/audio/namcowsg, package DEV.AUDIO.NAMCOWSG).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/namcowsg.lisp)
