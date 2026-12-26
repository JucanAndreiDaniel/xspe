# SPDX-License-Identifier: GPL-3.0-or-later
# Neo Geo (MVS / AES) (src/sys/neogeo/README.md): Motorola 68000 at 12 MHz (src/isa/m68k, model
# m68000, accesses routed through the machine's memory map via XSPE_M68K_BUS) and Zilog Z80 at
# 4 MHz (src/isa/z80) for sound, Yamaha YM2610 (src/dev/audio/ym2610, ay8910), with LSPC2 video (320x224 fix and sprite layers, 68 KiB VRAM,
# dual-bank palette RAM), backup RAM, watchdog, controller/DIP registers, and P-ROM / .neo loader.
# Both CPUs run in their interpreters by default; on x86-64 the 68000 runs in recompiled
# blocks (src/rec/m68k.lisp, neogeo.lisp; --interp or -DXSPE_MACHINE_INTERP=ON interprets it).
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "SNK Neo Geo")
set(XSPE_MACHINE_MAKER "SNK")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m68k z80 lspc2)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_MACHINE_REC m68k)
# block-table cap for M68000 code space (up to 4 MiB P-ROM) (2^15 slots, 2^14 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 15)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/ay8910 dev/audio/ym2610)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS lspc2:picture)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# its programs follow no calling convention (hand-written assembly): src/core/abi.lisp's none, no facts
set(XSPE_MACHINE_ABI none)
