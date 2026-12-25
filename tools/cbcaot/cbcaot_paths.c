/* cbcaot_paths.c - build-tree default runtime path for cbcaot --exec (CBCAOT_EXE_PATH), compiled
 * separately from cbcaot*.c so the generated C files and their objects are identical across worktrees.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <string.h>
#include "ctilrt.h"
#include "cbcaot_paths.h"

#ifndef CBCAOT_EXE_PATH
#define CBCAOT_EXE_PATH ""
#endif

#define CBCAOT_PATH_MAX 4096

typedef char cbcaot_exe_path_fits[sizeof(CBCAOT_EXE_PATH) <= CBCAOT_PATH_MAX ? 1 : -1];
static const char cbcaot_exe_path[CBCAOT_PATH_MAX] = CBCAOT_EXE_PATH;

int CTIL_N(host_cbcaot_path_byte)(unsigned int k)
{
	size_t n = strlen(cbcaot_exe_path);
	return k < n ? (int)(unsigned char)cbcaot_exe_path[k] : -1;
}
