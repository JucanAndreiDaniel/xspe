# SPDX-License-Identifier: GPL-3.0-or-later
# The Atari 2600 (Video Computer System, src/sys/a2600/README.md): the MOS 6507
# (src/isa/m6502, model mos6507: 13 address lines, no interrupts), the TIA
# (picture and sound) and the 6532 RIOT (RAM, ports, timer), raced cycle by
# cycle: the TIA's colour clock divided by three is the CPU's clock
# (src/sys/a2600/tia.lisp, riot.lisp, mem.lisp).
#
# The machine has no firmware and no services: the cartridge is the program,
# and hle, mle and lle are therefore the same machine. The three modes are
# listed, with no area to add or to leave out in any of them; the build
# switches (cmake/switch.cmake) put nothing of the machine's in or out.
#
# The 6507 runs in its interpreter (the interp switch: no 6502 -> x86-64
# recompiler yet) and every bus cycle goes through the machine's memory map
# (XSPE_M6502_BUS, src/isa/m6502/bus.lisp), which is where the devices are
# stepped: the TIA three colour clocks a cycle, the RIOT one.
set(XSPE_GUESTS m6502)
set(XSPE_M6502_MODELS mos6507)
set(XSPE_MACHINE_MODES hle mle lle)
set(XSPE_MACHINE_INTERP ON)
set(XSPE_M6502_BUS ON)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
