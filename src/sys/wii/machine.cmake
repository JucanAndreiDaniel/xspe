# SPDX-License-Identifier: GPL-3.0-or-later
# The Wii (src/sys/wii/README.md): Broadway (src/isa/ppc, model broadway: a 32-bit PowerPC 750CL with
# paired singles and 8 IBAT/8 DBAT) built on the GameCube's shared hardware (src/sys/gc, XSPE_MACHINE_BASE)
# with Wii's model (model.lisp, XSPE_GC_MODEL) and Hollywood additions (files.cmake: 64 MiB MEM2, Hollywood
# registers and minimal synchronous IOS HLE over IPC). The CPU is recompiled (src/sys/gc/loop.lisp; the
# interp switch or --interp interprets it); every access goes through the memory map behind Broadway's BATs
# (the ppc-bus switch, src/isa/ppc/bus.lisp); the presenter shows the VI's picture.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Nintendo Wii")
set(XSPE_MACHINE_MAKER "Nintendo")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS ppc gx gcdsp)
set(XSPE_MACHINE_REC ppc)
# block-table cap for 88 MiB RAM (2^18 slots, 2^17 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 18)
if(NOT DEFINED CACHE{XSPE_PPC_MODEL})
    set(XSPE_PPC_MODEL broadway CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
endif()
set(XSPE_MACHINE_MODES hle lle)
if(XSPE_MODE STREQUAL "lle")
    list(APPEND XSPE_GUESTS arm)
    set(XSPE_ARM_MODES a32)
    set(XSPE_A32_BUS ON)
    if(NOT DEFINED CACHE{XSPE_A32_MODELS})
        set(XSPE_A32_MODELS arm926ej CACHE STRING "AArch32 CPU models: src/isa/arm/a32/model/<model>.lisp, a list (cmake/models.cmake)")
    endif()
    xspe_isa_old_model(a32 XSPE_A32_MODEL)
    set(XSPE_MACHINE_DEVICE_AREAS dev/dev dev/storage/blk dev/storage/sdcard dev/storage/sdhci dev/net/wlan dev/usb/ohci sys/wii/lle)
endif()
set(XSPE_MACHINE_CPU ${XSPE_PPC_MODEL})
set(XSPE_MACHINE_START ${CMAKE_CURRENT_LIST_DIR}/../gc/start.lisp)
set(XSPE_PPC_BUS ON)
set(XSPE_MACHINE_BASE sys/gc)
set(XSPE_GC_MODEL ${CMAKE_CURRENT_LIST_DIR}/model.lisp)
set(XSPE_MACHINE_GPUS vk)
if(XSPE_GPU_HAS_VK)
    set(xspe_wii_gpu ${CMAKE_CURRENT_LIST_DIR}/../gc/gpupresent.lisp)
else()
    set(xspe_wii_gpu ${CMAKE_CURRENT_LIST_DIR}/../gc/gpugen.lisp)
    message(WARNING "GX (${XSPE_MACHINE}): XSPE_GPU=${XSPE_GPU} has no GX GPU pair; "
        "GX is drawn by the CPU reference rasterizer (src/sys/gc/gpugen.lisp). "
        "Use -DXSPE_GPU=vk (or leave XSPE_GPU=auto) for GPU-accelerated GX rendering.")
endif()
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/../gc/show.lisp ${xspe_wii_gpu} ${CMAKE_CURRENT_LIST_DIR}/../gc/main.lisp)
# for a host that gives guest memory a window of addresses and puts RAM behind the parts the machine uses alone
# (cmake/lv2plat.cmake): 512 MiB window; 0xOFFSET+MIB each: MEM1 (24 MiB), ARAM (16 MiB), locked cache (16 KiB in 1 MiB),
# MEM2 (64 MiB), and staging's start at 1E000000h (12 MiB; src/lib/util.lisp)
set(XSPE_MACHINE_MEM_WINDOW 536870912)
set(XSPE_MACHINE_MEM_PARTS 0x00000000+24 0x02000000+16 0x03000000+1 0x10000000+64 0x1E000000+12)
set(XSPE_MACHINE_PICTURE_PIXELS 414720)
set(XSPE_MACHINE_ABI ppc32-eabi)
