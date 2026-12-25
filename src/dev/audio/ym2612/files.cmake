# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha YM2612 (OPN2) 6-ch 4-op stereo FM + Ch3 special mode + LFO + SSG-EG + DAC + Timer A/B
# (src/dev/audio/ym2612, package DEV.AUDIO.YM2612).
include(${CMAKE_CURRENT_LIST_DIR}/../fm/files.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ym2612.lisp)
