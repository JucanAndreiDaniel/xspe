# SPDX-License-Identifier: GPL-3.0-or-later
# Magnavox Odyssey 2 / Philips Videopac G7000 (src/sys/odyssey2/README.md):
# Intel 8048 MCS-48 CPU at 5.37 MHz XTAL / 358 kHz machine clock (src/isa/mcs48),
# Intel 8244/8245 VDC 160x200 grid/character/sprite video & 24-bit shift-register
# audio, 128 B external RAM, P1/P2 banking & keyboard matrix, and cartridge/BIOS loader.
set(XSPE_MACHINE_NAME "Odyssey 2")
set(XSPE_MACHINE_MAKER "Magnavox")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS mcs48 i8244)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU mcs48)
set(XSPE_MACHINE_PIXELS i8244:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
