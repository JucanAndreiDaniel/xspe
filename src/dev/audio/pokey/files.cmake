# SPDX-License-Identifier: GPL-3.0-or-later
# Atari POKEY (C012294) 4-channel poly audio, RNG & timer IRQ chip (src/dev/audio/pokey, package DEV.AUDIO.POKEY).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/pokey.lisp)
