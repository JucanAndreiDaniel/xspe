/* xcc_paths.c - build-tree default paths for xcc (libc-dir, cbcaot, cbcaot-a64), compiled separately
 * from xcc.c so xcc.c and its object are identical across worktrees and shared with xcc_nodirs.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdint.h>
#include <string.h>
#include "ctilrt.h"
#include "xcc_paths.h"

#ifndef XCC_LIBC_DIR
#define XCC_LIBC_DIR ""
#endif
#ifndef XCC_CBCAOT
#define XCC_CBCAOT ""
#endif
#ifndef XCC_CBCAOT_A64
#define XCC_CBCAOT_A64 ""
#endif

int CTIL_N(host_xcc_path_byte)(unsigned int which, unsigned int k)
{
	static const char *const paths[3] = {XCC_LIBC_DIR, XCC_CBCAOT, XCC_CBCAOT_A64};
	const char *p;
	size_t n;
	if (which >= 3u)
		return -1;
	p = paths[which];
	n = strlen(p);
	return k < n ? (int)(unsigned char)p[k] : -1;
}
