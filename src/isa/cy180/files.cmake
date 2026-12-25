# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 180 Virtual State (src/isa/cy180/README.md): 64-bit two's-complement
# big-endian architecture with 16 x 64-bit X data registers, 16 x 48-bit A address
# registers, 48-bit Process Virtual Address (PVA: 4-bit ring, 12-bit segment, 32-bit
# byte offset), 16-bit and 32-bit instruction encodings, IEEE/Cyber-180 64-bit
# floating-point, and exchange/trap mechanisms ([C180VS]).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_cy180_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_cy180_models REPLACE "\\.lisp$" "")
if(NOT DEFINED XSPE_CY180_MODEL)
    set(XSPE_CY180_MODEL cy180 CACHE STRING "CDC Cyber 180 model: src/isa/cy180/model/<model>.lisp")
    set_property(CACHE XSPE_CY180_MODEL PROPERTY STRINGS ${xspe_cy180_models})
endif()
if(NOT XSPE_CY180_MODEL IN_LIST xspe_cy180_models)
    message(FATAL_ERROR "XSPE_CY180_MODEL=${XSPE_CY180_MODEL}: no such model (${xspe_cy180_models})")
endif()
function(xspe_cy180_files var model)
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
        ${d}/exec.lisp
        ${d}/enc.lisp
        ${d}/asm.lisp
        ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cy180_files(xspe_cy180_model_files ${XSPE_CY180_MODEL} "${XSPE_CY180_BUS}")
list(APPEND XSPE_LISP ${xspe_cy180_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
