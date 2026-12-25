# SPDX-License-Identifier: GPL-3.0-or-later
# Atari 800 home computer (src/sys/atari800/README.md): MOS 6502 at 1.79 MHz
# (src/isa/m6502, model mos6502, XSPE_M6502_BUS), Atari POKEY (src/dev/audio/pokey,
# D200h-D2FFh: 4-ch poly audio, RNG & timer IRQs), Motorola MC6821 PIA
# (src/dev/io/m6821, D300h-D3FFh), ANTIC display-list DMA + GTIA 128-colour
# 320x192 renderer (D000h/D400h, VBI NMI), 48 KiB RAM, and .XEX / ROM loader.
set(XSPE_MACHINE_NAME "Atari 800")
set(XSPE_MACHINE_MAKER "Atari")
set(XSPE_MACHINE_KIND computer)
set(XSPE_GUESTS m6502 antic)
xspe_machine_models(m6502 mos6502 REQUIRE mos6502)
set(XSPE_M6502_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/pokey dev/io/m6821)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU mos6502)
set(XSPE_MACHINE_PIXELS antic:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
