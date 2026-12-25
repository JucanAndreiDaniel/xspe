# SPDX-License-Identifier: GPL-3.0-or-later
# Sunplus S+core 32-bit RISC+DSP (src/isa/score/README.md): all 512 canonical
# encodings (424 on score7, 387 on score3) generated from GNU binutils 2.44
# opcodes/score7-dis.c and opcodes/score-dis.c (gen/, tools/isagen/score.lisp),
# P-bit 16/32/PCE/48 stream executor, encoders, assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_score_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_score_models REPLACE "\\.lisp$" "")
set(XSPE_SCORE_MODEL score7 CACHE STRING "S+core model: src/isa/score/model/<model>.lisp")
set_property(CACHE XSPE_SCORE_MODEL PROPERTY STRINGS ${xspe_score_models})
if(NOT XSPE_SCORE_MODEL IN_LIST xspe_score_models)
    message(FATAL_ERROR "XSPE_SCORE_MODEL=${XSPE_SCORE_MODEL}: no such model (${xspe_score_models})")
endif()
function(xspe_score_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defscore.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/compact.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_score_files(xspe_score_model_files ${XSPE_SCORE_MODEL})
list(APPEND XSPE_LISP ${xspe_score_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
