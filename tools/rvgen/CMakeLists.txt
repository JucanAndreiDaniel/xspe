# SPDX-License-Identifier: GPL-3.0-or-later
# rvgen: riscv-opcodes (arg_lut.csv, extensions/*) -> src/isa/rv64/gen/opcodes.lisp.
# Built only with -DXSPE_REGEN=ON, where cmake/deps.cmake provides riscv-opcodes.
add_executable(rvgen rvgen.c)
target_compile_options(rvgen PRIVATE -Wall -Wextra)

file(READ ${PROJECT_SOURCE_DIR}/cpmfile.json xspe_cpm_json)
string(JSON XSPE_RISCV_OPCODES_VERSION GET "${xspe_cpm_json}" riscv-opcodes version)
# the extensions read, in order: RV64G (I, M, A, F, D, Zicsr, Zifencei); add one
# here and regenerate to describe more of RISC-V
set(XSPE_RVGEN_ARGS -v ${XSPE_RISCV_OPCODES_VERSION}
    -e rv_i,rv64_i,rv_m,rv64_m,rv_a,rv64_a,rv_f,rv64_f,rv_d,rv64_d,rv_zicsr,rv_zifencei CACHE INTERNAL "")

# rewrite the committed file (then review and commit it)
add_custom_target(rv64-regen
    COMMAND rvgen ${XSPE_RVGEN_ARGS} -o ${PROJECT_SOURCE_DIR}/src/isa/rv64/gen/opcodes.lisp ${XSPE_RISCV_OPCODES_DIR}
    COMMENT "Regenerating src/isa/rv64/gen from riscv-opcodes ${XSPE_RISCV_OPCODES_VERSION}")
