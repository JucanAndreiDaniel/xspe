# SPDX-License-Identifier: GPL-3.0-or-later
# Williams 1st-generation MC6809 arcade board (src/sys/williams/README.md):
# Motorola MC6809 at 1.00 MHz (src/isa/m6809), dual Motorola MC6821 PIAs
# (src/dev/io/m6821, C804h/C80Ch), 304x256 4-bpp column-major bitmap framebuffer
# with 16-entry BBGGGRRR palette (C000h-C00Fh), SC2 hardware DMA blitter
# (CA00h-CA07h), scanline/VBlank PIA IRQs, watchdog (CBFFh), PIA0 sound DAC,
# 48 KiB RAM + 1 KiB CMOS + banked ROM loader.
set(XSPE_MACHINE_NAME "Williams 6809")
set(XSPE_MACHINE_MAKER "Williams")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m6809 wmsvid)
set(XSPE_MACHINE_BASE dev/io/m6821)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m6809)
set(XSPE_MACHINE_PIXELS wmsvid:screen)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
