# SPDX-License-Identifier: GPL-3.0-or-later
# NEC V810 / VUE (src/isa/v810/README.md): all 91 encodings (87 base V810 +
# 4 VUE extensions) generated from MAME's BSD-3-Clause v810dasm.cpp and v810.cpp
# (gen/, tools/isagen/v810.lisp), complete 16/32-bit integer, bit-string,
# memory/IO/CAXI atomic, IEEE 754 single-precision FPU and VUE semantics.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_v810_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_v810_models REPLACE "\\.lisp$" "")
if(NOT DEFINED XSPE_V810_MODEL)
    set(XSPE_V810_MODEL v810vue CACHE STRING "NEC V810 model: src/isa/v810/model/<model>.lisp")
    set_property(CACHE XSPE_V810_MODEL PROPERTY STRINGS ${xspe_v810_models})
endif()
if(NOT XSPE_V810_MODEL IN_LIST xspe_v810_models)
    message(FATAL_ERROR "XSPE_V810_MODEL=${XSPE_V810_MODEL}: no such model (${xspe_v810_models})")
endif()
function(xspe_v810_files var model)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(use_bus OFF)
    if(ARGC GREATER 2)
        set(use_bus "${ARGV2}")
    endif()
    set(l
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model/${model}.lisp
        ${d}/state.lisp)
    if(use_bus)
        list(APPEND l ${d}/bus.lisp)
    endif()
    list(APPEND l
        ${d}/defv810.lisp
        ${d}/gen/opcodes.lisp
        ${d}/ops.lisp
        ${d}/fpu.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_v810_files(xspe_v810_model_files ${XSPE_V810_MODEL} "${XSPE_V810_BUS}")
list(APPEND XSPE_LISP ${xspe_v810_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
