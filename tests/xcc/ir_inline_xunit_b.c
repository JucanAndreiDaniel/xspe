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

/* Framed callback function ending in a tail call: verifies clone frame patching and +o-tail+ liveness. */
int xunit_sink(int s, int n)
{
	int i;
	for (i = 0; i < n; i++)
		s += i;
	return s;
}

int xunit_each(const int *a, int n, int (*f)(int))
{
	int s = 0, i;
	for (i = 0; i < n; i++)
		s += f(a[i]);
	return xunit_sink(s, n);
}

/* Framed callback ending in a tail call that uses one load twice across its arguments:
 * catches opt-try-pin renaming an argument register loaded straight into r0 before +o-tail+. */
int xunit_sink_pin(int a, int b)
{
	int i;
	for (i = 0; i < 3; i++)
		a = a * 3 + b;
	return a;
}

int xunit_each_pin(const int *a, int n, int (*f)(int), int k)
{
	int s = 0, i;
	for (i = 0; i < n; i++)
		s += f(a[i]);
	return xunit_sink_pin(a[k], a[k] + s);
}

/* Recursive quicksort with callback comparator: verifies recursive + middle tail-call clone soundness. */
void xunit_qsort(int *a, int lo, int hi, int (*cmp)(int, int))
{
	int i = lo, j = hi, piv = a[(lo + hi) / 2], tmp;
	if (lo >= hi)
		return;
	while (i <= j) {
		while (cmp(a[i], piv) < 0)
			i++;
		while (cmp(a[j], piv) > 0)
			j--;
		if (i <= j) {
			tmp = a[i];
			a[i] = a[j];
			a[j] = tmp;
			i++;
			j--;
		}
	}
	if (lo < j)
		xunit_qsort(a, lo, j, cmp);
	if (i < hi)
		xunit_qsort(a, i, hi, cmp);
}
