# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha's OPL2 and OPL3 (opl.lisp): the register files, the timers and the status over the audio state's FM voices
# (src/core/audio/audfm.lisp). A machine lists dev/dev before it. ym3812.lisp: the one chip of a board, for
# DEFINE-MACHINE-SOUND.
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../../../core/audio/audfm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/opl.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ym3812.lisp)
