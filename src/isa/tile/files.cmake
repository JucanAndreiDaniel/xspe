# SPDX-License-Identifier: GPL-3.0-or-later
# Tilera TILE-Gx (64-bit) and TILEPro (32-bit) VLIW (src/isa/tile/README.md):
# encodings generated from GNU binutils 2.44 include/opcode/tile{gx,pro}.h and
# opcodes/tile{gx,pro}-opc.c (gen/, tools/isagen/tile.lisp), complete semantics
# across tilegx (313 instructions, 549 pipe encodings) and tilepro (208
# instructions, 403 pipe encodings), parallel 64-bit bundle executor, encoders,
# assembler and generic CPU cost model.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_tile_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_tile_models REPLACE "\\.lisp$" "")
set(XSPE_TILE_MODEL tilegx CACHE STRING "Tilera model: src/isa/tile/model/<model>.lisp")
set_property(CACHE XSPE_TILE_MODEL PROPERTY STRINGS ${xspe_tile_models})
if(NOT XSPE_TILE_MODEL IN_LIST xspe_tile_models)
    message(FATAL_ERROR "XSPE_TILE_MODEL=${XSPE_TILE_MODEL}: no such model (${xspe_tile_models})")
endif()
function(xspe_tile_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/deftile.lisp
        ${d}/gen/tilegx.lisp
        ${d}/gen/tilepro.lisp
        ${d}/alu.lisp
        ${d}/mem.lisp
        ${d}/flow.lisp
        ${d}/simd.lisp
        ${d}/fp.lisp
        ${d}/pro.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_tile_files(xspe_tile_model_files ${XSPE_TILE_MODEL})
list(APPEND XSPE_LISP ${xspe_tile_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
