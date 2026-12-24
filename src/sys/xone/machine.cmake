# SPDX-License-Identifier: GPL-3.0-or-later
# Microsoft Xbox One (src/sys/xone/README.md): x86-64 (AMD Jaguar) PE32+
# titles running on the shared x86-64 CPU/loader area (src/sys/x64) and the
# Xbox OS layer's runtime and console DLL HLE (src/os/xbox, src/os/xbox/hle) with
# the Gen8 Xbox One profile (profile.lisp: device type XboxOne, 5 GiB title
# DRAM working set, 32 MiB ESRAM). No GPU yet (GCN command streams to come).
# The HLE area answers a title's D3D12 calls on the dx12 model's reference state (src/os/xbox/hle/xd3d12.lisp), so dx12
# is a guest here too, at its default feature level.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Xbox One")
set(XSPE_MACHINE_MAKER "Microsoft")
set(XSPE_MACHINE_KIND home)
set(XSPE_GUESTS x86 dx12)
set(XSPE_MACHINE_OS xbox)
set(XSPE_X64_PARAMS ${CMAKE_CURRENT_LIST_DIR}/../xsx/params.lisp)
set(XSPE_XBOX_PROFILE ${CMAKE_CURRENT_LIST_DIR}/profile.lisp)
set(XSPE_MACHINE_MODES hle)
set(XSPE_MACHINE_AREAS os/xbox/hle)
set(XSPE_MACHINE_HLE_AREAS os/xbox/hle)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/../xsx/main.lisp)
# the calling convention its programs are compiled to (src/core/abi.lisp): Microsoft x64
set(XSPE_MACHINE_ABI win64)
