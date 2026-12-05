# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo DS (README.md): its ARM9 is an ARM946E-S running ARMv5TE's A32 and T16 (src/isa/a32 as a guest,
# the model arm946e, interpreted: the interp switch), every access of it through the DS's memory map (the
# a32-bus switch, src/isa/a32/bus.lisp, src/sys/nds/bus.lisp). The machine's own area (src/sys/nds: the card
# image's loader, the board: memory, VRAM banks, I/O, DMA, timers, the divider and the square root, the IPC
# FIFO, the card slot, the LCD's timing; the direct boot; the run loop) depends on no HLE. Its HLE is two areas
# (docs/design.md, "Build switches"), in the build with the hle switch on (XSPE_MODE=hle, the default and only
# mode now): sys/nds/bios, the ARM9 BIOS's calls and its interrupt vector, and sys/nds/arm7, the ARM7's
# answers over the IPC FIFO (the firmware, the clock, the touch screen, the power chip, the microphone, the save
# memory, the sound driver). As [SCARLETNX-NDS] has it, no ARM7 runs: its program is loaded and kept, not run.
set(XSPE_GUESTS a32 ndsgx nds2d)
set(XSPE_MACHINE_INTERP ON)
set(XSPE_A32_BUS ON)
# the DS's ARM9: ARMv5TE, the ARM946E-S with its CP15 (src/isa/a32/model/arm946e.lisp), unless the user's
# -DXSPE_A32_MODEL says otherwise (a9 brings the board up before that model is in the tree)
if(NOT DEFINED CACHE{XSPE_A32_MODEL})
    set(XSPE_A32_MODEL arm946e CACHE STRING "AArch32 CPU model: src/isa/a32/model/<model>.lisp")
endif()
set(XSPE_MACHINE_MODES hle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the ARM9's model
set(XSPE_MACHINE_CPU ${XSPE_A32_MODEL})
set(XSPE_MACHINE_AREAS sys/nds/bios sys/nds/arm7)
set(XSPE_MACHINE_HLE_AREAS sys/nds/bios sys/nds/arm7)
# the binary only: the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/gpushow.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
