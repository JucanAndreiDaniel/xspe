# SPDX-License-Identifier: GPL-3.0-or-later
# LatticeMico32 (src/isa/lm32/README.md): all 62 encodings generated from GNU
# binutils opcodes/lm32-{desc,opc}.c (gen/, tools/isagen/lm32.lisp), complete
# 32-bit big-endian semantics across lm32 (full) and lm32min (base-only) models.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_lm32_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_lm32_models REPLACE "\\.lisp$" "")
set(XSPE_LM32_MODEL lm32 CACHE STRING "LatticeMico32 model: src/isa/lm32/model/<model>.lisp")
set_property(CACHE XSPE_LM32_MODEL PROPERTY STRINGS ${xspe_lm32_models})
if(NOT XSPE_LM32_MODEL IN_LIST xspe_lm32_models)
    message(FATAL_ERROR "XSPE_LM32_MODEL=${XSPE_LM32_MODEL}: no such model (${xspe_lm32_models})")
endif()
function(xspe_lm32_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/sys.lisp
        ${d}/exc.lisp
        ${d}/deflm32.lisp
        ${d}/gen/opcodes.lisp
        ${d}/ops.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_lm32_files(xspe_lm32_model_files ${XSPE_LM32_MODEL})
list(APPEND XSPE_LISP ${xspe_lm32_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
