/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Shared-IR libc sqrt inlining to direct fsqrt64 (tools/xcc/src/optinl.lisp). */
#include <errno.h>
#include <math.h>
#include <stdio.h>

__attribute__((noinline))
double norm3(double x, double y, double z)
{
	return sqrt(x * x + y * y + z * z);
}

__attribute__((noinline))
double sqrt_abs(double x)
{
	return sqrt(fabs(x));
}

__attribute__((noinline))
double sqrt_gen(double x)
{
	return sqrt(x);
}

int main(void)
{
	double a = norm3(3.0, 4.0, 12.0);
	double b = sqrt_abs(-25.0);
	double c = sqrt_gen(16.0);
	errno = 0;
	double neg = sqrt_gen(-1.0);
	int neg_edom = (errno == EDOM);
	int neg_nan = (neg != neg);
	printf("%d %d %d %d %d\n", (int)(a * 1000.0 + 0.5), (int)(b * 1000.0 + 0.5),
	       (int)(c * 1000.0 + 0.5), neg_edom, neg_nan);
	return 0;
}
