# SPDX-License-Identifier: GPL-3.0-or-later
# Commodore 64 (src/sys/c64/README.md): MOS 6510 (src/isa/m6502, model mos6510, cycle-by-cycle
# bus via XSPE_M6502_BUS and built-in $0000/$0001 I/O port for PLA banking), 64 KiB RAM, 1 KiB
# Color RAM, VIC-II (text, bitmap, multicolour and sprites, raster IRQ), CIA1/CIA2 6526 timers
# and IRQs/NMIs, SID (src/dev/audio/sid), and PRG loader. Runs in the 6502 interpreter.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Commodore 64")
set(XSPE_MACHINE_MAKER "Commodore")
set(XSPE_MACHINE_KIND computer)
set(XSPE_GUESTS m6502 vic2)
set(XSPE_MACHINE_BASE dev/audio/sid)
xspe_machine_models(m6502 mos6510 REQUIRE mos6510)
set(XSPE_M6502_BUS ON)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU mos6510)
set(XSPE_MACHINE_PIXELS vic2:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# its programs follow no calling convention (hand-written assembly): src/core/abi.lisp's none, no facts
set(XSPE_MACHINE_ABI none)
