# SPDX-License-Identifier: GPL-3.0-or-later
# Emerson Arcadia 2001 console (src/sys/arcadia/README.md): Signetics 2650 CPU
# at 895 kHz (src/isa/s2650), Signetics 2637 UVI 128x208 8-colour tile/UDG/sprite
# video and 3-channel tone/noise audio, 512 B UVI/scratchpad RAM, VRLE VBlank
# Sense & IRQ, and 4/8 KiB cartridge ROM loader.
set(XSPE_MACHINE_NAME "Arcadia 2001")
set(XSPE_MACHINE_MAKER "Emerson")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS s2650 s2637)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU s2650)
set(XSPE_MACHINE_PIXELS s2637:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
