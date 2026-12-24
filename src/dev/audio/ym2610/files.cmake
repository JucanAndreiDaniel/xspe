# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha YM2610 (OPNB) sound chip (ym2610.lisp):
# 4-ch 4-op stereo FM + 3-ch SSG (via dev/audio/ay8910) + 6-ch ADPCM-A + 1-ch Delta-T ADPCM-B + Timer A/B IRQs.
include(${CMAKE_CURRENT_LIST_DIR}/../fm/files.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ym2610.lisp)
