# SPDX-License-Identifier: GPL-3.0-or-later
# Namco Z80 224x288 arcade board (src/sys/pacman/README.md): Zilog Z80 at
# 3.072 MHz (src/isa/z80), Namco 3-voice 4-bit wavetable sound generator
# (src/dev/audio/namcowsg, 5040h-505Fh), 28x36 portrait 8x8 tilemap (4000h-47FFh),
# 8 hardware 16x16 sprites (4FF0h/5060h), 32-entry BBGGGRRR colour PROM +
# 64x4 palette LUT, IM 2 VBlank IRQ vector latch (port 00h), and PACM/ROM loader.
set(XSPE_MACHINE_NAME "Namco Z80 Arcade")
set(XSPE_MACHINE_MAKER "Namco")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS z80 pacvid)
set(XSPE_MACHINE_REC z80)
# block-table cap for 64 KiB Z80 space (2^13 slots, 2^12 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 13)
set(XSPE_MACHINE_BASE dev/audio/namcowsg)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU z80)
set(XSPE_MACHINE_PIXELS pacvid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
