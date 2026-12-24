# SPDX-License-Identifier: GPL-3.0-or-later
# Creative's Sound Blaster cards (package.lisp): the SB 1.x to the SB16 as one card of five models: the DSP and its
# DMA (dsp.lisp), the mixers (mixer.lisp), the MPU-401 UART (mpu.lisp), the card's ports and its output (card.lisp).
# A machine lists dev/dev, dev/bus/isa and dev/audio/opl before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/dsp.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/mixer.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/card.lisp)
