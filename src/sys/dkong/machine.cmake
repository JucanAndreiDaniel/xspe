# SPDX-License-Identifier: GPL-3.0-or-later
# TKG4 dual-CPU arcade board (src/sys/dkong/README.md): Zilog Z80 main CPU at
# 3.072 MHz (src/isa/z80), Intel 8035 MCS-48 sound MCU at 6 MHz XTAL / 400 kHz
# machine clock (src/isa/mcs48), Intel 8255A PPI (src/dev/io/i8255), 224x256
# portrait 2-bpp tilemap (32x32) + 128 16x16 sprites + 256-entry RGB palette
# PROM, 8-bit sound DAC at 48 kHz, VBlank NMI, and flat/DKG4 bundle ROM loader.
set(XSPE_MACHINE_NAME "TKG4 Arcade")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS z80 mcs48 dkvid)
set(XSPE_MACHINE_REC z80)
# block-table cap for 64 KiB Z80 space (2^13 slots, 2^12 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 13)
set(XSPE_MACHINE_BASE dev/io/i8255)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU z80)
set(XSPE_MACHINE_PIXELS dkvid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
