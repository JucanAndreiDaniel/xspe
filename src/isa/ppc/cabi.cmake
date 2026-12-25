# SPDX-License-Identifier: GPL-3.0-or-later
# C compiler targets for 64-bit and 32-bit PowerPC.
xspe_cabi_target(ppc64-elf
    ABI ppc64-elf
    DEFISA util.lisp
    AOT_MODEL cell
    AOT_TARGET cbcaot_ppc64
    HOST_MACRO __powerpc64__
    PREDEF __powerpc__ 1 __powerpc64__ 1 __PPC__ 1 __PPC64__ 1 __BIG_ENDIAN__ 1)

xspe_cabi_target(ppc32-eabi
    ABI ppc32-eabi
    DEFISA util.lisp
    HOST_NAME ppc32
    AOT_MODEL gekko
    PREDEF __powerpc__ 1 __PPC__ 1 __BIG_ENDIAN__ 1)
