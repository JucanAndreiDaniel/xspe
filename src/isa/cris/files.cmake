# SPDX-License-Identifier: GPL-3.0-or-later
# Axis CRIS v10 / v32 (src/isa/cris/README.md): encodings generated from GNU
# binutils include/opcode/cris.h and opcodes/cris-opc.c (gen/,
# tools/isagen/cris.lisp), complete semantics across crisv32 and crisv10
# models, delay-slot and v10 prefix executor, encoders, assembler and cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_cris_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_cris_models REPLACE "\\.lisp$" "")
set(XSPE_CRIS_MODEL crisv32 CACHE STRING "CRIS model: src/isa/cris/model/<model>.lisp")
set_property(CACHE XSPE_CRIS_MODEL PROPERTY STRINGS ${xspe_cris_models})
if(NOT XSPE_CRIS_MODEL IN_LIST xspe_cris_models)
    message(FATAL_ERROR "XSPE_CRIS_MODEL=${XSPE_CRIS_MODEL}: no such model (${xspe_cris_models})")
endif()
function(xspe_cris_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/mmu.lisp
        ${d}/defcris.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/exc.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_cris_files(xspe_cris_model_files ${XSPE_CRIS_MODEL})
list(APPEND XSPE_LISP ${xspe_cris_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
