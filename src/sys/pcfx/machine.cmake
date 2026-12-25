# SPDX-License-Identifier: GPL-3.0-or-later
# NEC PC-FX (src/sys/pcfx/README.md): NEC V810 (uPD70732) at 21.48 MHz (src/isa/v810,
# model v810, 32-bit memory and separate I/O port bus via XSPE_V810_BUS), 2 MiB Main RAM,
# 1 MiB BIOS ROM, 32 KiB Backup RAM, dual HuC6270 VDCs (64 KiB VRAM each, 8x8 4bpp BG tiles,
# 64 sprites, VRAM/SATB DMA, RCR & VBlank IRQs), HuC6261 VCE (512x16-bit YUV844 palette and
# priority compositor), HuC6272 KING (512 KiB KRAM & SCSI/BG/ADPCM register bank), HuC6271
# RAINBOW / HuC6230 SoundBox stubs, 7-source priority ICU, programmable Timer, and BIOS/ELF32/flat loader.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "NEC PC-FX")
set(XSPE_MACHINE_MAKER "NEC")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS v810 huc6261)
set(XSPE_V810_MODEL v810)
set(XSPE_V810_BUS ON)
set(XSPE_MACHINE_MODES lle)
set(XSPE_MACHINE_CPU v810)
set(XSPE_MACHINE_PIXELS huc6261:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
