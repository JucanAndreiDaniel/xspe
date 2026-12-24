# SPDX-License-Identifier: GPL-3.0-or-later
# The Atari TIA's two sound channels (tiasound.lisp): AUDC0/1, AUDF0/1, AUDV0/1, each channel a divider, a 5-bit
# noise register and a 4-bit pulse register.
include(${CMAKE_CURRENT_LIST_DIR}/../../../core/soundchip.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/tiasound.lisp)
