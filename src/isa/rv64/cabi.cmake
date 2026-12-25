# SPDX-License-Identifier: GPL-3.0-or-later
# C compiler target for 64-bit RISC-V (LP64D).
xspe_cabi_target(riscv64-lp64d
    ABI lp64d
    DEFISA state.lisp
    AOT_MODEL rv64g
    HOST_MACRO __riscv
    PREDEF __riscv 1 __riscv_xlen 64)
