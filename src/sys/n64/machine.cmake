# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo 64: the VR4300 (src/isa/mips, model vr4300), the RCP's
# signal processor (the same ISA, model rsp) and display processor
# (src/isa/rdp); the hardware around them (src/sys/n64/files.cmake,
# README.md). Its guests run in their interpreters (the interp switch: no
# MIPS -> x86-64 recompiler yet; on an IA-32 host, XSPE_HOST=i386,
# -DXSPE_MACHINE_INTERP=OFF runs the VR4300 in recompiled blocks,
# src/rec/mipsi386.lisp); every CPU access goes through the N64's
# memory map with a physical address (the mips-bus switch,
# src/isa/mips/bus.lisp); the presenter (src/present) shows the VI's
# picture (present.lisp, show.lisp).
set(XSPE_GUESTS mips rdp)
set(XSPE_MIPS_MODELS vr4300 rsp)
# hle (the default): the boot ROM skipped, the cartridge's IPL3 run from
# DMEM; lle: also what only the boot ROM and test programs see, and --pif
# (src/sys/n64/README.md, "HLE and LLE"). The HLE's own area: the graphics
# microcode in HLE (src/sys/n64/gfx, the n64-gfx switch).
set(XSPE_MACHINE_MODES hle lle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the VR4300
set(XSPE_MACHINE_CPU vr4300)
set(XSPE_MACHINE_AREAS sys/n64/gfx)
set(XSPE_MACHINE_HLE_AREAS sys/n64/gfx)
# switches: interpreted, the CPU's accesses through the memory map
set(XSPE_MACHINE_INTERP ON)
set(XSPE_MIPS_BUS ON)
# the RDP's drawing goes to the Voodoo2 (the voodoo switch, src/isel/rdpvd.lisp) in an hle build on
# MS-DOS, where the card is the display. Elsewhere the RDP's own rasteriser draws: without a card the
# pair runs on the reference Voodoo, slower than the rasteriser and with other pixels.
# -DXSPE_VOODOO_GPU=ON|OFF decides in any build; lle keeps the rasteriser.
if(XSPE_PLATFORM STREQUAL "dos" AND NOT XSPE_MODE STREQUAL "lle")
    set(XSPE_VOODOO_GPU ON)
endif()
# the binary only: the picture shown through the presenter, the entry
# (on MS-DOS, XSPE_PLATFORM=dos: on the Voodoo2 instead, showvd.lisp)
if(XSPE_PLATFORM STREQUAL "dos")
    set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/showvd.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
else()
    set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
endif()
