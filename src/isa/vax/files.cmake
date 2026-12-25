# SPDX-License-Identifier: GPL-3.0-or-later
# The DEC VAX (src/isa/vax/README.md, package ISA.VAX): one description,
# instantiated for each CPU model of XSPE_VAX_MODELS (model/<name>.lisp),
# all of them by default. Opcodes and operand strings from binutils (gen/,
# tools/isagen/vax.lisp); the guest role (exec, exc, asm), the host role's encoders
# (enc) and prices (cost: core's generic CPU model).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
file(GLOB xspe_vax_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_vax_models REPLACE "\\.lisp$" "")
set(XSPE_VAX_MODELS vax780 vax780e uvax2 vax8600 nvax CACHE STRING "VAX CPU models: src/isa/vax/model/<model>.lisp, a list")
foreach(m ${XSPE_VAX_MODELS})
    if(NOT m IN_LIST xspe_vax_models)
        message(FATAL_ERROR "XSPE_VAX_MODELS: no model ${m} (${xspe_vax_models})")
    endif()
endforeach()
# xspe_vax_files(<var> <models>): the files of a description of MODELS
# (a list of model names) in load order
function(xspe_vax_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp)
    foreach(m ${models})
        list(APPEND l ${d}/model/${m}.lisp)
    endforeach()
    list(APPEND l ${d}/state.lisp ${d}/mmu.lisp ${d}/defvax.lisp ${d}/gen/opcodes.lisp ${d}/spec.lisp
        ${d}/exc.lisp ${d}/alu.lisp ${d}/flow.lisp ${d}/bits.lisp ${d}/queue.lisp
        ${d}/sys.lisp ${d}/string.lisp ${d}/decimal.lisp ${d}/fpu.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_vax_files(xspe_vax_l "${XSPE_VAX_MODELS}")
list(APPEND XSPE_LISP ${xspe_vax_l})
list(REMOVE_DUPLICATES XSPE_LISP)
