# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 200 / Model 205 (STAR-100 lineage, src/isa/cy200/README.md):
# 256 x 64-bit register file (R0 hardwired 0), 48-bit bit-addressed memory and P,
# 32-bit scalar instructions (32/64-bit integer, IEEE binary32/64 float, bit/byte/
# halfword/word indexed loads/stores, branches, exchange) and 64-bit descriptor-driven
# memory-to-memory vector instructions with control-vector bit-masking, gather/scatter,
# and sparse compress in strict sequential element order ([C205HR]).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_cy200_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_cy200_models REPLACE "\\.lisp$" "")
if(NOT DEFINED XSPE_CY200_MODEL)
    set(XSPE_CY200_MODEL cy205 CACHE STRING "CDC Cyber 200 model: src/isa/cy200/model/<model>.lisp")
    set_property(CACHE XSPE_CY200_MODEL PROPERTY STRINGS ${xspe_cy200_models})
endif()
if(NOT XSPE_CY200_MODEL IN_LIST xspe_cy200_models)
    message(FATAL_ERROR "XSPE_CY200_MODEL=${XSPE_CY200_MODEL}: no such model (${xspe_cy200_models})")
endif()
function(xspe_cy200_files var model)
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
        ${d}/mmu.lisp
        ${d}/sys.lisp
        ${d}/ops.lisp
        ${d}/vec.lisp
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cy200_files(xspe_cy200_model_files ${XSPE_CY200_MODEL} "${XSPE_CY200_BUS}")
list(APPEND XSPE_LISP ${xspe_cy200_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
