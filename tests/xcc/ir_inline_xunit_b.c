/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Cross-unit shared-IR inlining & clone specialisation callee (ir_inline_xunit.cmake). */

int xunit_mix(int a, int b)
{
	if (a < 0)
		return b - a * 2;
	return a * 3 + b;
}

__attribute__((noinline))
int xunit_kept(int x)
{
	return x + 5;
}

int xunit_apply(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += fn(arr[i]);
	return acc;
}
