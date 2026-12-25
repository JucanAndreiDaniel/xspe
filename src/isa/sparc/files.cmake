# SPDX-License-Identifier: GPL-3.0-or-later
# SPARC v7/v8/v9 (src/isa/sparc/README.md): encodings generated from GNU
# binutils include/opcode/sparc.h and opcodes/sparc-opc.c (gen/,
# tools/isagen/sparc.lisp), complete 32-bit (sparcv8) and 64-bit (sparcv9)
# integer, register-window, ASI/atomic, delay-slot/annulled branch, and
# IEEE 754 FPU semantics.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_sparc_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_sparc_models REPLACE "\\.lisp$" "")
set(XSPE_SPARC_MODEL sparcv9 CACHE STRING "SPARC model: src/isa/sparc/model/<model>.lisp")
set_property(CACHE XSPE_SPARC_MODEL PROPERTY STRINGS ${xspe_sparc_models})
if(NOT XSPE_SPARC_MODEL IN_LIST xspe_sparc_models)
    message(FATAL_ERROR "XSPE_SPARC_MODEL=${XSPE_SPARC_MODEL}: no such model (${xspe_sparc_models})")
endif()
function(xspe_sparc_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/mmu.lisp
        ${d}/sys.lisp
        ${d}/defsparc.lisp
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
xspe_sparc_files(xspe_sparc_model_files ${XSPE_SPARC_MODEL})
list(APPEND XSPE_LISP ${xspe_sparc_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
