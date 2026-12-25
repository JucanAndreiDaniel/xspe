/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Cross-unit shared-IR inlining & clone specialisation caller (ir_inline_xunit.cmake). */
#include <stdio.h>

extern int xunit_mix(int a, int b);
extern int xunit_kept(int x);
extern int xunit_apply(const int *arr, int n, int (*fn)(int));
extern int xunit_hop1(const int *arr, int n, int (*fn)(int));

static int add_ten(int x)
{
	return x + 10;
}

__attribute__((noinline))
int call_mix(int a, int b)
{
	return xunit_mix(a, b) + 1;
}

__attribute__((noinline))
int call_kept(int x)
{
	return xunit_kept(x) * 2;
}

__attribute__((noinline))
int call_apply(const int *arr, int n)
{
	return xunit_apply(arr, n, add_ten);
}

__attribute__((noinline))
int call_deep_hops(const int *arr, int n)
{
	return xunit_hop1(arr, n, add_ten);
}

int main(void)
{
	int data[5] = {1, 2, 3, 4, 5};
	int a = call_mix(7, 3);
	int b = call_mix(-4, 9);
	int c = call_kept(11);
	int d = call_apply(data, 5);
	int e = call_deep_hops(data, 5);
	printf("%d %d %d %d %d\n", a, b, c, d, e);
	return 0;
}
