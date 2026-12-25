/* xcc_paths.h - tools/xcc/xcc_paths.c's host function, declared before the generated C (force-included
 * in single-invocation builds too, so it includes nothing: unix.c sets its feature macros first).
 * SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef XCC_PATHS_H
#define XCC_PATHS_H
#define XCC_PATHS_CAT_(a, b) a##_##b
#define XCC_PATHS_CAT(a, b) XCC_PATHS_CAT_(a, b)
int XCC_PATHS_CAT(CTIL_PREFIX, host_xcc_path_byte)(unsigned int which, unsigned int k);
#endif
