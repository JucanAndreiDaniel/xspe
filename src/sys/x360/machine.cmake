# SPDX-License-Identifier: GPL-3.0-or-later
# Xbox 360 (src/sys/x360/README.md): tri-core IBM Xenon at 3.2 GHz (src/isa/ppc, model xenon,
# 64-bit big-endian PowerPC with VMX), 512 MiB unified GDDR3 memory map, XEX2 (uncompressed
# and basic-compressed basefile, ordinal imports; encrypted and LZX/delta sections refused by
# name) + ELF64/flat big-endian PPC64 loader, xboxkrnl.exe / xam.xex ordinal HLE dispatch,
# and VdSwap display framebuffer scan-out.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Xbox 360")
set(XSPE_MACHINE_MAKER "Microsoft")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS ppc)
if(NOT DEFINED CACHE{XSPE_PPC_MODEL})
    set(XSPE_PPC_MODEL xenon CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
endif()
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_OS x360krnl)
set(XSPE_MACHINE_CPU ${XSPE_PPC_MODEL})
set(XSPE_MACHINE_REC ppc)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI ppc64-elf)
