# SPDX-License-Identifier: GPL-3.0-or-later
# Atmel/Microchip AVR (src/isa/avr/README.md): encodings generated from GNU
# binutils include/opcode/avr.h (gen/, tools/isagen/avr.lisp), complete
# semantics across avrxmegau, avr5 and avrtiny models, guest executor,
# encoders, assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_avr_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_avr_models REPLACE "\\.lisp$" "")
set(XSPE_AVR_MODEL avrxmegau CACHE STRING "AVR model: src/isa/avr/model/<model>.lisp")
set_property(CACHE XSPE_AVR_MODEL PROPERTY STRINGS ${xspe_avr_models})
if(NOT XSPE_AVR_MODEL IN_LIST xspe_avr_models)
    message(FATAL_ERROR "XSPE_AVR_MODEL=${XSPE_AVR_MODEL}: no such model (${xspe_avr_models})")
endif()
function(xspe_avr_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/sys.lisp
        ${d}/defavr.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/des.lisp
        ${d}/exc.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_avr_files(xspe_avr_model_files ${XSPE_AVR_MODEL})
list(APPEND XSPE_LISP ${xspe_avr_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
