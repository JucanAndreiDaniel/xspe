# SPDX-License-Identifier: GPL-3.0-or-later
# Sega System 16B 16-bit arcade board (src/sys/segas16/README.md): Motorola
# 68000 at 10 MHz (src/isa/m68k, model m68000, XSPE_M68K_BUS), Zilog Z80 sound
# CPU at 4 MHz (src/isa/z80), Yamaha YM2151 OPM 8-ch FM (src/dev/audio/ym2151),
# dual 320x224 scrolling tilemap planes, 16B hardware sprites, 15-bit Palette
# RAM, 64 KiB 68k Work RAM, Level 4 VBlank IRQ, and S16B / raw 68k ROM loader.
set(XSPE_MACHINE_NAME "System 16B")
set(XSPE_MACHINE_MAKER "Sega")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m68k z80 s16bvid)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_MACHINE_REC m68k)
# block-table cap for M68000 code space (2^15 slots, 2^14 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 15)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/ym2151)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS s16bvid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
