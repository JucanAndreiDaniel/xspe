# SPDX-License-Identifier: GPL-3.0-or-later
# ARC (src/isa/arc/README.md): encodings generated from GNU binutils
# opcodes/arc-tbl.h (gen/, tools/isagen/arc.lisp). One model per build.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_arc_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_arc_models REPLACE "\\.lisp$" "")
set(XSPE_ARC_MODEL archs CACHE STRING "ARC model: src/isa/arc/model/<model>.lisp")
set_property(CACHE XSPE_ARC_MODEL PROPERTY STRINGS ${xspe_arc_models})
if(NOT XSPE_ARC_MODEL IN_LIST xspe_arc_models)
    message(FATAL_ERROR "XSPE_ARC_MODEL=${XSPE_ARC_MODEL}: no such model (${xspe_arc_models})")
endif()
function(xspe_arc_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/mmu.lisp
        ${d}/sys.lisp
        ${d}/sem.lisp
        ${d}/defarc.lisp
        ${d}/gen/opcodes.lisp
        ${d}/exc.lisp
        ${d}/exec.lisp
        ${d}/asm.lisp
        ${d}/enc.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_arc_files(xspe_arc_model_files ${XSPE_ARC_MODEL})
list(APPEND XSPE_LISP ${xspe_arc_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
