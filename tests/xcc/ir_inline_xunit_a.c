/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Cross-unit shared-IR inlining & clone specialisation caller (ir_inline_xunit.cmake). */
#include <stdio.h>

extern int xunit_mix(int a, int b);
extern int xunit_kept(int x);
extern int xunit_apply(const int *arr, int n, int (*fn)(int));
extern int xunit_hop1(const int *arr, int n, int (*fn)(int));
extern int xunit_each(const int *a, int n, int (*f)(int));
extern int xunit_each_pin(const int *a, int n, int (*f)(int), int k);
extern void xunit_qsort(int *a, int lo, int hi, int (*cmp)(int, int));

static int add_ten(int x)
{
	return x + 10;
}

static int mul_three(int x)
{
	return x * 3;
}

static int cmp_int(int a, int b)
{
	return (a > b) - (a < b);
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

__attribute__((noinline))
int call_each_tail(const int *arr, int n)
{
	return xunit_each(arr, n, mul_three);
}

int main(void)
{
	int data[5] = {1, 2, 3, 4, 5};
	int v[3] = {1, 2, 3};
	int qs[8] = {5, 1, 8, 3, 7, 2, 6, 4};
	int a = call_mix(7, 3);
	int b = call_mix(-4, 9);
	int c = call_kept(11);
	int d = call_apply(data, 5);
	int e = call_deep_hops(data, 5);
	int f = call_each_tail(v, 3);
	int g = xunit_each_pin(v, 3, mul_three, 1);
	int qsum = 0, i;
	xunit_qsort(qs, 0, 7, cmp_int);
	for (i = 0; i < 8; i++)
		qsum = qsum * 10 + qs[i];
	printf("%d %d %d %d %d %d %d %d\n", a, b, c, d, e, f, g, qsum);
	return 0;
}
