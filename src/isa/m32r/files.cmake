# SPDX-License-Identifier: GPL-3.0-or-later
# Mitsubishi/Renesas M32R (src/isa/m32r/README.md): encodings generated from
# GNU binutils opcodes/m32r-{opc.h,opc.c,desc.c} (gen/, tools/isagen/m32r.lisp),
# complete semantics across m32r2, m32rx and m32r models, parallel 16+16 packet
# executor, encoders, assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_m32r_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_m32r_models REPLACE "\\.lisp$" "")
set(XSPE_M32R_MODEL m32r2 CACHE STRING "M32R model: src/isa/m32r/model/<model>.lisp")
set_property(CACHE XSPE_M32R_MODEL PROPERTY STRINGS ${xspe_m32r_models})
if(NOT XSPE_M32R_MODEL IN_LIST xspe_m32r_models)
    message(FATAL_ERROR "XSPE_M32R_MODEL=${XSPE_M32R_MODEL}: no such model (${xspe_m32r_models})")
endif()
function(xspe_m32r_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defm32r.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/dsp.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_m32r_files(xspe_m32r_model_files ${XSPE_M32R_MODEL})
list(APPEND XSPE_LISP ${xspe_m32r_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
