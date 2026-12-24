# SPDX-License-Identifier: GPL-3.0-or-later
# DJI Sparrow 2 (djis2) CEVA-X DSP & audio device (src/dev/audio/djis2/README.md).
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/djis2.lisp)
