# SPDX-License-Identifier: GPL-3.0-or-later
# Macintosh Quadra 800 (src/sys/mac/quadra800/README.md): MC68040 at 33 MHz
# (src/isa/m68k, model m68040 with XSPE_M68K_BUS), 8 MiB DRAM, 1 MiB ROM
# ($40800000 with VIA1 PA4 overlay at $00000000), DAFB 1 MiB VRAM ($F9000000) &
# RAMDAC CLUT ($F9800000: 1/8/16/32bpp 640x480), dual 6522 VIAs (VIA1 IPL 1,
# VIA2 IPL 2), SCC/SCSI stubs, and ROM / flat 68040 binary loader.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Macintosh Quadra 800")
set(XSPE_MACHINE_MAKER "Apple")
set(XSPE_MACHINE_KIND computer)
set(XSPE_GUESTS m68k dafbvid)
xspe_machine_models(m68k m68040 REQUIRE m68040)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68040)
set(XSPE_MACHINE_PIXELS dafbvid:screen)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# its programs follow no host calling convention (68040 assembly / ROM): src/core/abi.lisp's none
set(XSPE_MACHINE_ABI none)
