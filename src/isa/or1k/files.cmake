# SPDX-License-Identifier: GPL-3.0-or-later
# OpenRISC 1000 (src/isa/or1k/README.md): encodings generated from GNU
# binutils opcodes/or1k-{desc,opc}.c (gen/, tools/isagen/or1k.lisp), complete
# ORBIS32 + ORFPX32 + ORFPX64A32 semantics across or32 and or32nd models.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_or1k_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_or1k_models REPLACE "\\.lisp$" "")
set(XSPE_OR1K_MODEL or32 CACHE STRING "OpenRISC 1000 model: src/isa/or1k/model/<model>.lisp")
set_property(CACHE XSPE_OR1K_MODEL PROPERTY STRINGS ${xspe_or1k_models})
if(NOT XSPE_OR1K_MODEL IN_LIST xspe_or1k_models)
    message(FATAL_ERROR "XSPE_OR1K_MODEL=${XSPE_OR1K_MODEL}: no such model (${xspe_or1k_models})")
endif()
function(xspe_or1k_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/mmu.lisp
        ${d}/sys.lisp
        ${d}/exc.lisp
        ${d}/defor1k.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/fpu.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_or1k_files(xspe_or1k_model_files ${XSPE_OR1K_MODEL})
list(APPEND XSPE_LISP ${xspe_or1k_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
