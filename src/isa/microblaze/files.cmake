# SPDX-License-Identifier: GPL-3.0-or-later
# Xilinx/AMD MicroBlaze (src/isa/microblaze/README.md): all 146 encodings
# generated from QEMU's target/microblaze/insns.decode (gen/,
# tools/isagen/microblaze.lisp), full semantics across mbeb and mbel models.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_mb_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_mb_models REPLACE "\\.lisp$" "")
set(XSPE_MICROBLAZE_MODEL mbeb CACHE STRING "MicroBlaze model: src/isa/microblaze/model/<model>.lisp")
set_property(CACHE XSPE_MICROBLAZE_MODEL PROPERTY STRINGS ${xspe_mb_models})
if(NOT XSPE_MICROBLAZE_MODEL IN_LIST xspe_mb_models)
    message(FATAL_ERROR "XSPE_MICROBLAZE_MODEL=${XSPE_MICROBLAZE_MODEL}: no such model (${xspe_mb_models})")
endif()
function(xspe_microblaze_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/mmu.lisp
        ${d}/exc.lisp
        ${d}/defmb.lisp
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
xspe_microblaze_files(xspe_mb_model_files ${XSPE_MICROBLAZE_MODEL})
list(APPEND XSPE_LISP ${xspe_mb_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
