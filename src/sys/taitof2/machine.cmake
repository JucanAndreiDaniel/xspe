# SPDX-License-Identifier: GPL-3.0-or-later
# Taito F2 16-bit arcade board (src/sys/taitof2/README.md): Motorola 68000 at
# 12 MHz (src/isa/m68k, model m68000, XSPE_M68K_BUS), Zilog Z80 sound CPU at
# 4 MHz (src/isa/z80), Yamaha YM2610 OPNB FM+SSG+ADPCM-A/B (src/dev/audio/ym2610,
# src/dev/audio/ay8910), TC0100SCN 320x224 2-scroll + FG0 tilemap, TC0200OBJ 16x16
# sprites, 4096-colour RGB555 palette RAM, TC0140SYT sound latch, JAMMA inputs,
# and flat P-ROM / TF2! bundle loader.
set(XSPE_MACHINE_NAME "Taito F2")
set(XSPE_MACHINE_MAKER "Taito")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m68k z80 tf2vid)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_MACHINE_REC m68k)
# block-table cap for M68000 code space (2^15 slots, 2^14 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 15)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/ay8910 dev/audio/ym2610)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS tf2vid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
