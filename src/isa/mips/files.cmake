# SPDX-License-Identifier: GPL-3.0-or-later
# MIPS (src/isa/mips/README.md, docs/isa.md): one description, instantiated
# for each CPU model of LPS3_MIPS_MODELS (model/<name>.lisp), the PS1's
# R3000A and the PS2's R5900 by default (a machine narrows it: the PS1
# needs r3000a only, the PS2 r5900 and r3000a, its IOP). Encodings from
# binutils (gen/, tools/mipsgen); the guest role (exec, asm) and the host
# role's encoders (enc).
file(GLOB lps3_mips_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM lps3_mips_models REPLACE "\\.lisp$" "")
set(LPS3_MIPS_MODELS r3000a r5900 CACHE STRING "MIPS CPU models: src/isa/mips/model/<model>.lisp, a list")
foreach(m ${LPS3_MIPS_MODELS})
    if(NOT m IN_LIST lps3_mips_models)
        message(FATAL_ERROR "LPS3_MIPS_MODELS: no model ${m} (${lps3_mips_models})")
    endif()
endforeach()
list(APPEND LPS3_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/model.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp)
# a machine with a memory map (devices, mirrors) sets LPS3_MIPS_BUS in its
# machine.cmake: every load, store and fetch then goes through functions it
# defines again (bus.lisp)
if(LPS3_MIPS_BUS)
    list(APPEND LPS3_LISP ${CMAKE_CURRENT_LIST_DIR}/bus.lisp)
endif()
foreach(m ${LPS3_MIPS_MODELS})
    list(APPEND LPS3_LISP ${CMAKE_CURRENT_LIST_DIR}/model/${m}.lisp)
endforeach()
list(APPEND LPS3_LISP
    ${CMAKE_CURRENT_LIST_DIR}/defmips.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/opcodes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mips1.lisp)
# the R3000A's own: its coprocessor 0 (the PS1's) and its coprocessor 2, the GTE
if(r3000a IN_LIST LPS3_MIPS_MODELS)
    list(APPEND LPS3_LISP
        ${CMAKE_CURRENT_LIST_DIR}/cop0r3k.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gte.lisp)
endif()
# the R5900's (MIPS III, the EE's own, COP0, MMI, FPU, VU0 macro mode)
if(r5900 IN_LIST LPS3_MIPS_MODELS)
    list(APPEND LPS3_LISP
        ${CMAKE_CURRENT_LIST_DIR}/mips3.lisp
        ${CMAKE_CURRENT_LIST_DIR}/ee.lisp
        ${CMAKE_CURRENT_LIST_DIR}/cop0.lisp
        ${CMAKE_CURRENT_LIST_DIR}/mmi.lisp
        ${CMAKE_CURRENT_LIST_DIR}/eefloat.lisp
        ${CMAKE_CURRENT_LIST_DIR}/fpu.lisp
        ${CMAKE_CURRENT_LIST_DIR}/vu0.lisp)
endif()
list(APPEND LPS3_LISP
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
