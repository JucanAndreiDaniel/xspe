# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation (PS1): the R3000A (src/isa/mips, model r3000a) and its
# GTE, the GPU (src/isa/psxgpu); the hardware around them
# (src/sys/ps1/files.cmake), the HLE BIOS (sys/ps1/bios). Its guests run
# in their interpreters (no MIPS -> x86-64 recompiler yet); every CPU
# access goes through the PS1's memory map (LPS3_MIPS_BUS,
# src/isa/mips/bus.lisp); its picture is VRAM's display area shown through
# Vulkan by its own glue (present.lisp), not by src/present (the RSX's).
set(LPS3_GUESTS mips psxgpu)
set(LPS3_MACHINE_INTERP ON)
set(LPS3_MIPS_BUS ON)
set(LPS3_MACHINE_PRESENTER OFF)
set(LPS3_MACHINE_AREAS sys/ps1/bios)
set(LPS3_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
