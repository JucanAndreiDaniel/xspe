# SPDX-License-Identifier: GPL-3.0-or-later
# MOS 6581/8580 SID 3-voice synthesizer (src/dev/audio/sid, package DEV.AUDIO.SID).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/sid.lisp)
