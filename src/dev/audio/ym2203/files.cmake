# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha YM2203 (OPN) 3-ch 4-op FM + integrated 3-ch SSG + Timer A/B (src/dev/audio/ym2203, package DEV.AUDIO.YM2203).
include(${CMAKE_CURRENT_LIST_DIR}/../fm/files.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ym2203.lisp)
