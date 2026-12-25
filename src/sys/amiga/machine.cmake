# SPDX-License-Identifier: GPL-3.0-or-later
# Amiga 500 (OCS) (src/sys/amiga/README.md): Motorola 68000 at 7.09 MHz PAL (src/isa/m68k, model
# m68000, accesses routed through the machine's 24-bit memory map via XSPE_M68K_BUS), Chip RAM
# and Slow RAM, OCS custom chips at DFF000h (Agnus Copper & Blitter, Denise 6-bitplane/RGB444
# scanline renderer, Paula DMACON/INTENA/INTREQ), dual 8520 CIA-A/CIA-B timers, and AmigaDOS
# Hunk executable / raw binary / Kickstart ROM loader.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Commodore Amiga")
set(XSPE_MACHINE_MAKER "Commodore")
set(XSPE_MACHINE_KIND computer)
set(XSPE_GUESTS m68k denise)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS denise:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
