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

/* 5-level transitive higher-order chain exceeding +inl-max-rounds+ (3):
 * exercises clone-round cap without Pass 1 / Pass 2 label-layout drift. */
int xunit_hop5(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += fn(arr[i]) + 1;
	return acc;
}

int xunit_hop4(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += arr[i];
	return acc + xunit_hop5(arr, n, fn);
}

int xunit_hop3(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += arr[i];
	return acc + xunit_hop4(arr, n, fn);
}

int xunit_hop2(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += arr[i];
	return acc + xunit_hop3(arr, n, fn);
}

int xunit_hop1(const int *arr, int n, int (*fn)(int))
{
	int acc = 0, i;
	for (i = 0; i < n; i++)
		acc += arr[i];
	return acc + xunit_hop2(arr, n, fn);
}
