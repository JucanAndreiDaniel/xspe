# SPDX-License-Identifier: GPL-3.0-or-later
# mipsgen: binutils' opcodes/mips-opc.c -> src/isa/mips/gen/opcodes.lisp.
# Built only with -DLPS3_REGEN=ON, where cmake/deps.cmake provides binutils.
add_executable(mipsgen mipsgen.c)
target_compile_options(mipsgen PRIVATE -Wall -Wextra)

file(READ ${PROJECT_SOURCE_DIR}/cpmfile.json lps3_cpm_json)
string(JSON LPS3_BINUTILS_VERSION GET "${lps3_cpm_json}" binutils version)
# the targets, NAME:ISA-LEVEL[:binutils CPU flag]: one per CPU model of
# src/isa/mips/model (the PS1's R3000A is MIPS I; the PS2's R5900 is MIPS
# III with the EE's own instructions, INSN_5900). Add a model's target here
# and regenerate.
set(LPS3_MIPSGEN_ARGS -v ${LPS3_BINUTILS_VERSION} -t r3000a:1 -t r5900:3:INSN_5900 CACHE INTERNAL "")

# rewrite the committed file (then review and commit it)
add_custom_target(mips-regen
    COMMAND mipsgen ${LPS3_MIPSGEN_ARGS} -o ${PROJECT_SOURCE_DIR}/src/isa/mips/gen/opcodes.lisp ${LPS3_MIPS_OPC}
    COMMENT "Regenerating src/isa/mips/gen from binutils ${LPS3_BINUTILS_VERSION}")
