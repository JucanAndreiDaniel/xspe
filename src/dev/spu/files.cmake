# SPDX-License-Identifier: GPL-3.0-or-later
# The voices of the PlayStation sound chips (spu.lisp): ADPCM blocks, the
# Gaussian interpolation, the ADSR envelope, pitch and noise, a bank of 24
# that the PS1's SPU and each core of the PS2's SPU2 make (their
# XSPE_MACHINE_BASE). The chip keeps its registers, its RAM and its mix.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spu.lisp)
