# SPDX-License-Identifier: GPL-3.0-or-later
# LoongArch (src/isa/loongarch/README.md): all 1723 encodings generated from
# QEMU's target/loongarch (gen/, tools/isagen/loongarch.lisp), full scalar
# semantics across la64 (357 instructions) and la32 (183 instructions) models.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_la_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_la_models REPLACE "\\.lisp$" "")
set(XSPE_LOONGARCH_MODEL la64 CACHE STRING "LoongArch model: src/isa/loongarch/model/<model>.lisp")
set_property(CACHE XSPE_LOONGARCH_MODEL PROPERTY STRINGS ${xspe_la_models})
if(NOT XSPE_LOONGARCH_MODEL IN_LIST xspe_la_models)
    message(FATAL_ERROR "XSPE_LOONGARCH_MODEL=${XSPE_LOONGARCH_MODEL}: no such model (${xspe_la_models})")
endif()
function(xspe_loongarch_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/defla.lisp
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
xspe_loongarch_files(xspe_la_model_files ${XSPE_LOONGARCH_MODEL})
list(APPEND XSPE_LISP ${xspe_la_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
