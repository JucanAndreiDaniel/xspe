# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo GameCube: the Gekko (src/isa/ppc, model gekko: a 32-bit PowerPC 750 with paired
# singles) and the hardware around it (src/sys/gc/files.cmake, README.md). Its CPU is recompiled
# (src/sys/gc/loop.lisp; the interp switch or --interp interprets it); every access goes through the
# GameCube's memory map behind the 750's BATs (the ppc-bus switch, src/isa/ppc/bus.lisp); the
# presenter shows the VI's picture (present.lisp, show.lisp).
# the Gekko, and GX (src/isa/gx): the graphics processor's command stream and reference rasterizer
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Nintendo GameCube")
set(XSPE_MACHINE_MAKER "Nintendo")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS ppc gx gcdsp)
# the guest whose recompiler runs the Gekko (cmake/switch.cmake): the PowerPC's (src/rec/ppc<host>.lisp), its
# plans searched for the build's model
set(XSPE_MACHINE_REC ppc)
# block-table cap for 24 MiB main RAM (2^17 slots, 2^16 blocks; host limit stays upper bound)
set(XSPE_MACHINE_REC_SLOT_BITS 17)
# the CPU model, unless the user's -DXSPE_PPC_MODEL says otherwise
if(NOT DEFINED CACHE{XSPE_PPC_MODEL})
    set(XSPE_PPC_MODEL gekko CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
endif()
# hle (the only mode so far): the IPL is not run; a DOL starts as the IPL leaves one (dol.lisp)
set(XSPE_MACHINE_MODES hle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake)
set(XSPE_MACHINE_CPU ${XSPE_PPC_MODEL})
set(XSPE_MACHINE_START ${CMAKE_CURRENT_LIST_DIR}/start.lisp)
set(XSPE_PPC_BUS ON)
# the GPU host it is described for: Vulkan, through the presenter (the VI's picture)
set(XSPE_MACHINE_GPUS vk)
# the binary only: GX drawn through the presenter (gpupresent.lisp over src/present/vkgfx.lisp on Vulkan hosts,
# else gpugen.lisp with the reference rasterizer), the picture shown through it, the entry
if(XSPE_GPU_HAS_VK)
    set(xspe_gc_gpu ${CMAKE_CURRENT_LIST_DIR}/gpupresent.lisp)
else()
    set(xspe_gc_gpu ${CMAKE_CURRENT_LIST_DIR}/gpugen.lisp)
    message(WARNING "GX (${XSPE_MACHINE}): XSPE_GPU=${XSPE_GPU} has no GX GPU pair; "
        "GX is drawn by the CPU reference rasterizer (src/sys/gc/gpugen.lisp). "
        "Use -DXSPE_GPU=vk (or leave XSPE_GPU=auto) for GPU-accelerated GX rendering.")
endif()
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/show.lisp ${xspe_gc_gpu} ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# for a host that gives guest memory a window of addresses and puts RAM behind the parts the machine uses alone
# (cmake/lv2plat.cmake): 512 MiB window; 0xOFFSET+MIB each: MEM1 (24 MiB), ARAM (16 MiB), locked cache (16 KiB in 1 MiB),
# and staging's start at 1E000000h (12 MiB; src/lib/util.lisp)
set(XSPE_MACHINE_MEM_WINDOW 536870912)
set(XSPE_MACHINE_MEM_PARTS 0x00000000+24 0x02000000+16 0x03000000+1 0x1E000000+12)
set(XSPE_MACHINE_PICTURE_PIXELS 414720)
# PowerPC 32-bit EABI calling convention (src/core/abi.lisp)
set(XSPE_MACHINE_ABI ppc32-eabi)
