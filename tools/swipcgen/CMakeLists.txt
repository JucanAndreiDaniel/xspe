# SPDX-License-Identifier: GPL-3.0-or-later
# swipcgen: Horizon's IPC interfaces, src/sys/horizon/ipc/gen/ifaces.lisp (committed), from ScarletNX's .swipc files
# (cmake/horizon.cmake: the target horizon_ipc_gen rewrites the file; the test horizon_ipc_regen checks it).
add_executable(swipcgen swipcgen.c)
target_compile_options(swipcgen PRIVATE -std=c99 -Wall -Wextra)
