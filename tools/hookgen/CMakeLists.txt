# SPDX-License-Identifier: GPL-3.0-or-later
# hookgen: Horizon's nn hooks, src/sys/horizon/nn/gen/hooks.lisp (committed), from ScarletNX's .hook files
# (cmake/horizon.cmake: the target horizon_hook_gen rewrites the file; the test horizon_hook_regen checks it).
add_executable(hookgen hookgen.c)
target_compile_options(hookgen PRIVATE -std=c99 -Wall -Wextra)
