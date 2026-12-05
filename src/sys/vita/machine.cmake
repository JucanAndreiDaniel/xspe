# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation Vita (README.md): its CPU is a Cortex-A9 running A32, T32 and T16 (src/isa/a32 as a guest,
# interpreted by default; -DXSPE_MACHINE_INTERP=OFF builds the recompiler to x86-64 instead, the pair a32x86:
# src/isel/a32x86*.lisp, src/rec/a32x86*.lisp, not complete yet: README.md, "Gaps"). The machine's own area
# (src/sys/vita: the memory map, the loader of SELF and SCE ELF modules, the CPU's run loop, the display) has no
# family to share with; its HLE (the OS's libraries by NID, the kernel's threads, files, the system's services)
# is an area of its own, sys/vita/hle: an HLE area (docs/design.md, "Build switches"), in the build with the hle
# switch on (XSPE_MODE=hle, the default).
# XSPE_MODE=lle leaves it out: the machine loads the game and runs it raw, every import of the system unresolved.
set(XSPE_GUESTS a32 usse gxm)
set(XSPE_MACHINE_INTERP ON)
# the Vita's CPU model: the Cortex-A9's ARMv7-A, VFPv3-D32 and NEON (src/isa/a32/model/a9.lisp), unless the
# user's -DXSPE_A32_MODEL says otherwise
if(NOT DEFINED CACHE{XSPE_A32_MODEL})
    set(XSPE_A32_MODEL a9 CACHE STRING "AArch32 CPU model: src/isa/a32/model/<model>.lisp (a57, a9)")
endif()
set(XSPE_MACHINE_MODES hle lle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the Cortex-A9's model
set(XSPE_MACHINE_CPU ${XSPE_A32_MODEL})
set(XSPE_MACHINE_AREAS sys/vita/hle)
set(XSPE_MACHINE_HLE_AREAS sys/vita/hle)
# the binary only: the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
