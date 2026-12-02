# SPDX-License-Identifier: GPL-3.0-or-later
# svcgen: Horizon's SVC table, <build>/gen/svc.lisp, from ScarletNX's hos.svc (cmake/horizon.cmake).
add_executable(svcgen svcgen.c)
target_compile_options(svcgen PRIVATE -Wall -Wextra)
