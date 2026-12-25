# SPDX-License-Identifier: GPL-3.0-or-later
# Fujitsu FR-V VLIW (src/isa/frv/README.md): all 743 canonical 32-bit
# big-endian encodings generated from GNU binutils 2.44 opcodes/frv-desc.c
# and opcodes/frv-opc.c (gen/, tools/isagen/frv.lisp), complete semantics
# across frv, fr550, fr500 and fr400 models, VLIW packet executor, encoders,
# assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_frv_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_frv_models REPLACE "\\.lisp$" "")
set(XSPE_FRV_MODEL frv CACHE STRING "FR-V model: src/isa/frv/model/<model>.lisp")
set_property(CACHE XSPE_FRV_MODEL PROPERTY STRINGS ${xspe_frv_models})
if(NOT XSPE_FRV_MODEL IN_LIST xspe_frv_models)
    message(FATAL_ERROR "XSPE_FRV_MODEL=${XSPE_FRV_MODEL}: no such model (${xspe_frv_models})")
endif()
function(xspe_frv_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/deffrv.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/fpu.lisp
        ${d}/media.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_frv_files(xspe_frv_model_files ${XSPE_FRV_MODEL})
list(APPEND XSPE_LISP ${xspe_frv_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
