# SPDX-License-Identifier: GPL-3.0-or-later
# CPS-1 16-bit arcade board (src/sys/cps1/README.md): Motorola 68000 at 10 MHz
# (src/isa/m68k, model m68000, XSPE_M68K_BUS), Zilog Z80 sound CPU at 4 MHz
# (src/isa/z80), Yamaha YM2151 OPM 8-ch FM (src/dev/audio/ym2151), OKI MSM6295 4-ch
# ADPCM (src/dev/audio/msm6295), CPS-A/B 384x224 3-scroll + OBJ sprite PPU, 192 KiB
# GFX RAM, 64 KiB 68000 Work RAM, JAMMA inputs, and CPS1 bundle / P-ROM loader.
set(XSPE_MACHINE_NAME "CPS-1")
set(XSPE_MACHINE_MAKER "Capcom")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m68k z80 cps1ppu)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_MACHINE_REC m68k)
# block-table cap for M68000 code space (2^15 slots, 2^14 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 15)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/ym2151 dev/audio/msm6295)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS cps1ppu:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
