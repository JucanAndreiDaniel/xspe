# SPDX-License-Identifier: GPL-3.0-or-later
# Analog Devices Blackfin (src/isa/bfin/README.md): 16-bit and 32-bit formats
# generated from GNU binutils 2.44 include/opcode/bfin.h and opcodes/bfin-dis.c
# (gen/, tools/isagen/bfin.lisp), complete semantics across bf533, bf561 and
# bf609 models, 16/32/64-bit multi-issue guest executor with hardware loops,
# encoders, assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_bfin_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_bfin_models REPLACE "\\.lisp$" "")
set(XSPE_BFIN_MODEL bf533 CACHE STRING "Blackfin model: src/isa/bfin/model/<model>.lisp")
set_property(CACHE XSPE_BFIN_MODEL PROPERTY STRINGS ${xspe_bfin_models})
if(NOT XSPE_BFIN_MODEL IN_LIST xspe_bfin_models)
    message(FATAL_ERROR "XSPE_BFIN_MODEL=${XSPE_BFIN_MODEL}: no such model (${xspe_bfin_models})")
endif()
function(xspe_bfin_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defbfin.lisp
        ${d}/gen/opcodes.lisp
        ${d}/ctrl.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/dsp.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_bfin_files(xspe_bfin_model_files ${XSPE_BFIN_MODEL})
list(APPEND XSPE_LISP ${xspe_bfin_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
