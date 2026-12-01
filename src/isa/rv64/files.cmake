# SPDX-License-Identifier: GPL-3.0-or-later
# RISC-V RV64, the skeleton of a new ISA (docs/isa.md, src/isa/rv64/README.md):
# the encodings of RV64G from riscv-opcodes (gen/, tools/rvgen), the
# semantics of a few RV64I instructions, the guest role (exec, asm) and the
# host role's encoders (enc). No cost model and no recompiler layer yet, so
# -DXSPE_HOST=rv64 configures but does not build the emulator binary.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defrv.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/opcodes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rv64i.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp)
