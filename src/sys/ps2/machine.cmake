# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation 2: the Emotion Engine's R5900 core (MIPS, model r5900),
# its vector units (src/isa/vu), the GS (src/isa/gs); the EE kernel and the
# IOP's modules as HLE (src/sys/ps2/README.md). The binary interprets the
# guests: there is no MIPS -> x86-64 recompiler yet.
set(XSPE_GUESTS mips gs vu)
# high-level emulated only: the EE kernel and the IOP's modules are HLE, in
# src/sys/ps2 itself for now (not yet an area of their own, so not in
# XSPE_MACHINE_HLE_AREAS)
set(XSPE_MACHINE_MODES hle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the EE's R5900
set(XSPE_MACHINE_CPU r5900)
# switches (cmake/switch.cmake): interpreted
set(XSPE_MACHINE_INTERP ON)
set(XSPE_MACHINE_AREAS)
# the EE's loads, stores and fetches go through its memory map (mem.lisp
# defines src/isa/mips/bus.lisp's functions again); the presenter
# (src/present) shows the GS's picture (present.lisp)
set(XSPE_MIPS_BUS ON)
# the IOP's root counters, a bank of the shared description (src/dev/rcnt); the
# SPU2 (src/dev/spu2), its voices two banks of the sound chips' (src/dev/spu); the
# USB host controller (src/dev/ohci, on the baseline device src/dev/dev)
set(XSPE_MACHINE_BASE dev/rcnt dev/spu dev/spu2 dev/dev dev/ohci)
# the binary only: the picture shown through the presenter, the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
