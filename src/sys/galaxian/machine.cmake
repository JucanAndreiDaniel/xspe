# SPDX-License-Identifier: GPL-3.0-or-later
# Galaxian-class Z80 arcade board (src/sys/galaxian/README.md): Zilog Z80 at
# 3.072 MHz (src/isa/z80), AY-3-8910 PSG (src/dev/audio/ay8910), 224x256 portrait
# video with 17-bit LFSR scrolling colour starfield, per-column scrolled 32x32
# 2-bpp tilemap, 8 16x16 sprites, 8 bullets/missiles, 32-entry BBGGGRRR colour
# PROM, VBlank NMI, watchdog, and flat/GALX bundle ROM loader.
set(XSPE_MACHINE_NAME "Galaxian Hardware")
set(XSPE_MACHINE_MAKER "Namco")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS z80 galvid)
set(XSPE_MACHINE_REC z80)
# block-table cap for 64 KiB Z80 space (2^13 slots, 2^12 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 13)
set(XSPE_MACHINE_BASE dev/audio/ay8910)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU z80)
set(XSPE_MACHINE_PIXELS galvid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
