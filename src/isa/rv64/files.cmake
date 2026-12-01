# SPDX-License-Identifier: GPL-3.0-or-later
# RISC-V RV64, the skeleton of a new ISA (docs/isa.md, src/isa/rv64/README.md):
# the encodings of RV64G from riscv-opcodes (gen/, tools/rvgen), the
# semantics of a few RV64I instructions, the guest role (exec, asm) and the
# host role's encoders (enc). No cost model and no recompiler layer yet, so
# -DXSPE_HOST=rv64 configures but does not build the emulator binary.
# XSPE_RV64_MODEL: the RISC-V model the build loads (model/<name>.lisp, a
# core defmodel: the extensions it has)
file(GLOB xspe_rv64_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/model ${CMAKE_CURRENT_LIST_DIR}/model/*.lisp)
list(TRANSFORM xspe_rv64_models REPLACE "\\.lisp$" "")
set(XSPE_RV64_MODEL rv64i CACHE STRING "RISC-V model: src/isa/rv64/model/<model>.lisp")
set_property(CACHE XSPE_RV64_MODEL PROPERTY STRINGS ${xspe_rv64_models})
if(NOT XSPE_RV64_MODEL IN_LIST xspe_rv64_models)
    message(FATAL_ERROR "XSPE_RV64_MODEL=${XSPE_RV64_MODEL}: no such model (${xspe_rv64_models})")
endif()
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/model/${XSPE_RV64_MODEL}.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defrv.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/opcodes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rv64i.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
