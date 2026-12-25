# SPDX-License-Identifier: GPL-3.0-or-later
# TI MSP430 / MSP430X (src/isa/msp430/README.md): encodings generated from GNU
# binutils include/opcode/msp430-decode.h and opcodes/msp430-decode.opc
# (gen/, tools/isagen/msp430.lisp), complete 16-bit (msp430) and 20-bit
# (msp430x) addressing modes, constant generators, BCD DADD, extension-word
# repeats, MOVA/ADDA/SUBA/CMPA/CALLA/PUSHM/POPM/RRCM/RRAM/RLAM/RRUM semantics.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_msp430_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_msp430_models REPLACE "\\.lisp$" "")
set(XSPE_MSP430_MODEL msp430x CACHE STRING "MSP430 model: src/isa/msp430/model/<model>.lisp")
set_property(CACHE XSPE_MSP430_MODEL PROPERTY STRINGS ${xspe_msp430_models})
if(NOT XSPE_MSP430_MODEL IN_LIST xspe_msp430_models)
    message(FATAL_ERROR "XSPE_MSP430_MODEL=${XSPE_MSP430_MODEL}: no such model (${xspe_msp430_models})")
endif()
function(xspe_msp430_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defmsp430.lisp
        ${d}/gen/opcodes.lisp
        ${d}/ops.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_msp430_files(xspe_msp430_model_files ${XSPE_MSP430_MODEL})
list(APPEND XSPE_LISP ${xspe_msp430_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
