# SPDX-License-Identifier: GPL-3.0-or-later
# XSPE_PPC_MODEL: the PowerPC model the build loads (model/<name>.lisp,
# model.lisp); a machine sets its default before this (the PS3's: cell)
file(GLOB xspe_ppc_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_ppc_models REPLACE "\\.lisp$" "")
set(XSPE_PPC_MODEL cell CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
set_property(CACHE XSPE_PPC_MODEL PROPERTY STRINGS ${xspe_ppc_models})
if(NOT XSPE_PPC_MODEL IN_LIST xspe_ppc_models)
    message(FATAL_ERROR "XSPE_PPC_MODEL=${XSPE_PPC_MODEL}: no such model (${xspe_ppc_models})")
endif()
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/model.lisp
    ${CMAKE_CURRENT_LIST_DIR}/model/${XSPE_PPC_MODEL}.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/util.lisp
    ${CMAKE_CURRENT_LIST_DIR}/alu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/branch.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ldst.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sfp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vmx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
