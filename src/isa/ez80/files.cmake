# SPDX-License-Identifier: GPL-3.0-or-later
# Zilog eZ80 (src/isa/ez80/README.md): all 839 main/CB/ED/DD/FD opcodes
# generated from GNU binutils opcodes/z80-dis.c (gen/, tools/isagen/ez80.lisp),
# full 24-bit ADL and 16-bit Z80 mode semantics with .SIS/.LIS/.SIL/.LIL suffixes.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_ez80_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_ez80_models REPLACE "\\.lisp$" "")
set(XSPE_EZ80_MODEL ez80adl CACHE STRING "eZ80 model: src/isa/ez80/model/<model>.lisp")
set_property(CACHE XSPE_EZ80_MODEL PROPERTY STRINGS ${xspe_ez80_models})
if(NOT XSPE_EZ80_MODEL IN_LIST xspe_ez80_models)
    message(FATAL_ERROR "XSPE_EZ80_MODEL=${XSPE_EZ80_MODEL}: no such model (${xspe_ez80_models})")
endif()
function(xspe_ez80_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp
        ${d}/sys.lisp
        ${d}/defez80.lisp
        ${d}/gen/opcodes.lisp
        ${d}/sem.lisp
        ${d}/exec.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp
        PARENT_SCOPE)
endfunction()
xspe_ez80_files(xspe_ez80_model_files ${XSPE_EZ80_MODEL})
list(APPEND XSPE_LISP ${xspe_ez80_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
