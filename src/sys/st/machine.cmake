# SPDX-License-Identifier: GPL-3.0-or-later
# Atari ST (src/sys/st/README.md): MC68000 at 8 MHz (src/isa/m68k, model m68000,
# bus-cycle callbacks via XSPE_M68K_BUS), 512 KiB-4 MiB ST RAM, optional TOS ROM
# ($FC0000 / $E00000), ST Shifter (320x200x16, 640x200x4, 640x400 mono), MC68901 MFP
# timers and vectored IRQs, YM2149 PSG (src/dev/audio/ay8910), ACIA stubs, and GEMDOS .PRG/.TOS loader.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Atari ST")
set(XSPE_MACHINE_MAKER "Atari")
set(XSPE_MACHINE_KIND computer)
set(XSPE_GUESTS m68k stshifter)
set(XSPE_MACHINE_BASE dev/audio/ay8910)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS stshifter:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# its programs follow no host calling convention (68000 assembly / GEMDOS .PRG): src/core/abi.lisp's none
set(XSPE_MACHINE_ABI none)
