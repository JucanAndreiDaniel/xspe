/* hzmath.c - <math.h>'s series functions on the Switch (../console/mathcon.h), with AArch64's square root.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with -fno-builtin, as hzrt.c is.
 */
double conm_fsqrt(double x);
double conm_fsqrt(double x)
{
	double r;
	__asm__("fsqrt %d0, %d1" : "=w"(r) : "w"(x));
	return r;
}
#include "mathcon.h"
