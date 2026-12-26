# SPDX-License-Identifier: GPL-3.0-or-later
# CAVE 1st-Generation 68000 arcade board (src/sys/cave/README.md): Motorola 68000
# at 14 MHz (src/isa/m68k, model m68000, XSPE_M68K_BUS), OKI MSM6295 4-ch ADPCM
# (src/dev/audio/msm6295), 320x240, one scrolling tilemap + 256 16x16 sprites + RGB555
# palette, inputs, and flat / CAVE multi-ROM bundle loader.
set(XSPE_MACHINE_NAME "CAVE 1st Gen")
set(XSPE_MACHINE_MAKER "CAVE")
set(XSPE_MACHINE_KIND arcade)
set(XSPE_GUESTS m68k cavevid)
xspe_machine_models(m68k m68000 REQUIRE m68000)
set(XSPE_MACHINE_REC m68k)
# block-table cap for M68000 code space (2^15 slots, 2^14 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 15)
set(XSPE_M68K_BUS ON)
set(XSPE_MACHINE_BASE dev/audio/msm6295)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_CPU m68000)
set(XSPE_MACHINE_PIXELS cavevid:picture)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
set(XSPE_MACHINE_ABI none)
