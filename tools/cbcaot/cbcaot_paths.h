/* cbcaot_paths.h - tools/cbcaot/cbcaot_paths.c's host function, declared before the generated C
 * (force-included in single-invocation builds too, so it includes nothing: unix.c sets its feature macros first).
 * SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef CBCAOT_PATHS_H
#define CBCAOT_PATHS_H
#define CBCAOT_PATHS_CAT_(a, b) a##_##b
#define CBCAOT_PATHS_CAT(a, b) CBCAOT_PATHS_CAT_(a, b)
int CBCAOT_PATHS_CAT(CTIL_PREFIX, host_cbcaot_path_byte)(unsigned int k);
#endif
