# SPDX-License-Identifier: GPL-3.0-or-later
# the ISA's name in pair file names (src/isel/spuspv.lisp ...)
set(XSPE_PAIR_NAME_spirv spv)
# XSPE_COST_GPU: the SPIR-V cost model the build loads (cost/<model>.lisp,
# docs/cost.md) when SPIR-V is a GPU host of the build; else its default
file(GLOB xspe_gpu_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/cost ${CMAKE_CURRENT_LIST_DIR}/cost/*.lisp)
list(TRANSFORM xspe_gpu_models REPLACE "\\.lisp$" "")
set(xspe_spirv_cost gt1030)
if("spirv" IN_LIST XSPE_GPU_ISAS)
    set(XSPE_COST_GPU ${xspe_spirv_cost} CACHE STRING "SPIR-V cost model: src/isa/spirv/cost/<model>.lisp")
    set_property(CACHE XSPE_COST_GPU PROPERTY STRINGS ${xspe_gpu_models})
    if(NOT XSPE_COST_GPU IN_LIST xspe_gpu_models)
        message(FATAL_ERROR "XSPE_COST_GPU=${XSPE_COST_GPU}: no such model (${xspe_gpu_models})")
    endif()
    set(xspe_spirv_cost ${XSPE_COST_GPU})
endif()
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/grammar.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/kinds.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/insts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/glsl450.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/int.lisp
    ${CMAKE_CURRENT_LIST_DIR}/flt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/comp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ext450.lisp
    ${CMAKE_CURRENT_LIST_DIR}/emit.lisp
    ${CMAKE_CURRENT_LIST_DIR}/shade.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cost/${xspe_spirv_cost}.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cost.lisp)
