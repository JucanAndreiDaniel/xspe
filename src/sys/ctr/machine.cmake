# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo 3DS (README.md): its application CPU is the ARM11 MPCore running A32, T32 and T16 (src/isa/a32 as
# a guest, interpreted). The machine's own area (src/sys/ctr: the memory map and FCRAM's pages, the loader of CIA,
# NCSD, NCCH and 3DSX, the CPU's run loop, the GPU: src/isa/pica as a guest, drawn by the pair src/isel/picavk.lisp) has no family to share with;
# Horizon's kernel and its services (the SVCs, threads, handles, the IPC and the system's services) are an area
# of their own, sys/ctr/kernel: an HLE area (docs/design.md, "Build switches"), in the build with the hle switch
# on (XSPE_MODE=hle, the default). XSPE_MODE=lle leaves it out: the machine loads the program and runs it raw,
# up to its first SVC.
set(XSPE_GUESTS a32 pica)
set(XSPE_MACHINE_INTERP ON)
# the CPU model: the ARM11 MPCore's ARMv6K with VFPv2 and its CP15 (src/isa/a32/model/arm11.lisp), unless the
# user's -DXSPE_A32_MODEL says otherwise
if(NOT DEFINED CACHE{XSPE_A32_MODEL})
    set(XSPE_A32_MODEL arm11 CACHE STRING "AArch32 CPU model: src/isa/a32/model/<model>.lisp (arm11, a9, ...)")
endif()
set(XSPE_MACHINE_MODES hle lle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the ARM11's model
set(XSPE_MACHINE_CPU ${XSPE_A32_MODEL})
set(XSPE_MACHINE_AREAS sys/ctr/kernel)
set(XSPE_MACHINE_HLE_AREAS sys/ctr/kernel)
# the binary only: the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
