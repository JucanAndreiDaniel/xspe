# SPDX-License-Identifier: GPL-3.0-or-later
# PC Engine / TurboGrafx-16 (src/sys/pce/README.md): Hudson HuC6280 at 7.16 MHz (src/isa/m6502,
# model huc6280, cycle-by-cycle 21-bit bus via XSPE_M6502_BUS and built-in MPR0-7 MMU), 8 KiB
# Work RAM, 8 KiB Backup RAM, HuC6270 VDC (64 KiB VRAM, 8x8 4bpp BG tiles, 64 sprites, VRAM/SATB
# DMA, RCR & VBlank IRQs), HuC6260 VCE (512x9-bit GRB333 palette), HuC6280 Timer/PSG/IRQ/Joypad
# hardware page, and .pce HuCard loader.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "PC Engine / TurboGrafx-16")
set(XSPE_MACHINE_MAKER "NEC")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS m6502 huc6270)
xspe_machine_models(m6502 huc6280 REQUIRE huc6280)
set(XSPE_M6502_BUS ON)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU huc6280)
set(XSPE_MACHINE_PIXELS huc6270:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
