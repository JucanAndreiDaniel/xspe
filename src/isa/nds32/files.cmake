# SPDX-License-Identifier: GPL-3.0-or-later
# Andes NDS32 / AndeStar V3 (src/isa/nds32/README.md): all 676 encodings
# generated from GNU binutils 2.44 (gen/, tools/isagen/nds32.lisp), full scalar
# + FPU semantics across v3f (386 instructions) and v3m (238 instructions).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_nds32_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_nds32_models REPLACE "\\.lisp$" "")
set(XSPE_NDS32_MODEL v3f CACHE STRING "NDS32 model: src/isa/nds32/model/<model>.lisp")
set_property(CACHE XSPE_NDS32_MODEL PROPERTY STRINGS ${xspe_nds32_models})
if(NOT XSPE_NDS32_MODEL IN_LIST xspe_nds32_models)
    message(FATAL_ERROR "XSPE_NDS32_MODEL=${XSPE_NDS32_MODEL}: no such model (${xspe_nds32_models})")
endif()
function(xspe_nds32_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defnds.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/fpu.lisp
        ${d}/sys.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_nds32_files(xspe_nds32_model_files ${XSPE_NDS32_MODEL})
list(APPEND XSPE_LISP ${xspe_nds32_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
