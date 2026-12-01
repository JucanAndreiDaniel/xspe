# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation 2: the Emotion Engine's R5900 core (MIPS, model r5900),
# its vector units (src/isa/vu), the GS (src/isa/gs); the EE kernel and the
# IOP's modules as HLE (src/sys/ps2/README.md). The binary interprets the
# guests: there is no MIPS -> x86-64 recompiler yet.
set(XSPE_GUESTS mips gs vu)
set(XSPE_MACHINE_INTERP ON)
set(XSPE_MACHINE_AREAS)
# the EE's loads, stores and fetches go through its memory map (mem.lisp
# defines src/isa/mips/bus.lisp's functions again); the presenter
# (src/present) shows the GS's picture (present.lisp)
set(XSPE_MIPS_BUS ON)
# the binary only: the picture shown through the presenter, the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
