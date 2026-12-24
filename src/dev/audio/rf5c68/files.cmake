# SPDX-License-Identifier: GPL-3.0-or-later
# The Ricoh RF5C68, eight PCM voices over 64 KiB of wave RAM (src/dev/audio/rf5c68, package DEV.AUDIO.RF5C68).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
set(XSPE_RF5C68
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/rf5c68.lisp)
list(APPEND XSPE_LISP ${XSPE_RF5C68})
