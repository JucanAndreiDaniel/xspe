/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Correctness stress test for tools/xcc/src/opt.lisp (-O0 vs -O2 bit-exact equivalence). */
#include <math.h>
#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>

static int side_calls = 0;

static int side_ret(int v)
{
	side_calls += 1;
	return v;
}

/* Pure leaf (frame-elimination candidate) */
static uint64_t leaf_arith(uint64_t a, uint64_t b, int32_t s)
{
	uint64_t r = 0;
	r += (a + 0) + (0 + b);
	r += (a - 0) + (a - a);
	r += (a * 1) + (1 * b) + (a * 0) + (0 * b);
	r += (a ^ a) + (a & 0) + (a & ~0ULL) + (a | 0) + (a | a) + (a & a);
	r += (a << 0) + (a >> 0);
	/* Power-of-two strength reduction (unsigned) */
	r += (a * 8ULL) + (a / 16ULL) + (a % 32ULL);
	r += (a / 1ULL) + (a % 1ULL);
	/* Signed div/rem with negative dividends: must NOT turn into unsigned shift/mask */
	int32_t d1 = s / 4;
	int32_t m1 = s % 4;
	int32_t d2 = s / 8;
	int32_t m2 = s % 8;
	int32_t d3 = s / 1;
	int32_t m3 = s % 1;
	r += (uint64_t)(uint32_t)(d1 * 3 + m1 * 7 + d2 * 11 + m2 * 13 + d3 + m3);
	/* Low-mask -> zext8/16/32 and wraparound */
	r += (a & 0xFFULL) + (b & 0xFFFFULL) + (a & 0xFFFFFFFFULL);
	r += (uint64_t)((a == a) + (a != a) + (a < a) + (a <= a));
	return r;
}

/* Pure leaf with loop */
static uint32_t leaf_sum_bytes(const uint8_t *p, size_t n)
{
	uint32_t acc = 0;
	for (size_t i = 0; i < n; i++)
		acc += p[i];
	return acc;
}

/* Volatile + aliased-pointer test: optimizer must NOT forward across volatile or aliased stores */
static int test_volatile_and_alias(int seed)
{
	volatile int v = seed;
	int *nonvol = (int *)&v;
	int r0 = v;
	*nonvol = seed + 17;
	int r1 = v;
	v = seed + 31;
	v = seed + 47;
	int r2 = v;

	int x = seed + 1;
	int *px = &x;
	*px = seed + 99;
	int r3 = x;

	int arr[4] = {1, 2, 3, 4};
	int *pa = &arr[2];
	int before = arr[2];
	*pa = seed + 55;
	int after = arr[2];
	return r0 * 3 + r1 * 5 + r2 * 7 + r3 * 11 + before * 13 + after * 17;
}

/* Constant-branch folding & unreachable elimination */
static int test_const_branches(int x)
{
	int acc = x;
	if (1)
		acc += 10;
	else
		acc += 999;
	if (0)
		acc += 777;
	else
		acc += 20;
	while (0)
		acc += 555;
	if (x > 0) {
		acc += 5;
		goto done;
		acc += 12345;
	}
	acc += 2;
done:
	return acc;
}

/* Short-circuit side effects and compare-with-zero upper-bit edge cases */
static int test_short_circuit_and_cmpz(uint64_t big)
{
	side_calls = 0;
	int a = side_ret(0) && side_ret(1);
	int b = side_ret(1) || side_ret(1);
	int c = side_ret(1) && side_ret(2);
	int d = side_ret(0) || side_ret(3);
	int sc = side_calls;

	/* Upper 32 bits non-zero, low 32 bits zero: (uint32_t)big == 0 must be true! */
	uint32_t lo = (uint32_t)big;
	int z1 = (lo == 0) ? 100 : 200;
	int z2 = (lo != 0) ? 300 : 400;
	int z3 = (((uint32_t)(big + 1ULL)) == 0) ? 500 : 600;
	int z4 = (big != 0) ? 700 : 800;
	return a + b * 2 + c * 4 + d * 8 + sc * 16 + z1 + z2 + z3 + z4;
}

/* LVN address pinning + index mutation mid-block + struct field updates */
struct vec4 {
	double x, y, z, m;
};

static struct vec4 g_vec[4] = {
	{1.5, -2.25, 3.0, 0.5},
	{-0.75, 4.5, -1.25, 1.25},
	{2.0, 1.0, -3.5, 2.0},
	{-4.0, 0.25, 2.5, 0.75},
};

static long test_lvn_struct_and_fp(void)
{
	int i = 0, j = 1;
	/* Repeated accesses to g_vec[i] and g_vec[j] in one block */
	double dx = g_vec[i].x - g_vec[j].x;
	double dy = g_vec[i].y - g_vec[j].y;
	double dz = g_vec[i].z - g_vec[j].z;
	double d2 = dx * dx + dy * dy + dz * dz;
	double inv = 1.0 / sqrt(d2);
	g_vec[i].x += dx * g_vec[j].m * inv;
	g_vec[i].y += dy * g_vec[j].m * inv;
	g_vec[i].z += dz * g_vec[j].m * inv;
	/* Mutate index i mid-block: pinned address for old i MUST NOT be reused! */
	i += 2;
	double s2 = g_vec[i].x + g_vec[i].y + g_vec[i].z + g_vec[i].m;

	/* NaN semantics: nan == nan is 0, nan != nan is 1 (must NOT fold!) */
	volatile double z = 0.0;
	double nanv = z / z;
	int nan_eq = (nanv == nanv);
	int nan_ne = (nanv != nanv);
	int nan_lt = (nanv < nanv);
	int nan_le = (nanv <= nanv);

	double total = g_vec[0].x + g_vec[0].y + g_vec[0].z + s2;
	return (long)(total * 1000000.0) + nan_eq * 1000 + nan_ne * 100 + nan_lt * 10 + nan_le;
}

/* Narrow stores (st8/st16/st32) with redundant zext/sext forwarding */
static uint64_t test_narrow_stores(uint64_t seed)
{
	uint8_t b8[8];
	uint16_t b16[4];
	uint32_t b32[4];
	uint64_t x = seed;
	for (int i = 0; i < 8; i++) {
		x = x * 6364136223846793005ULL + 1442695040888963407ULL;
		b8[i] = (uint8_t)x;
	}
	for (int i = 0; i < 4; i++) {
		x = x * 6364136223846793005ULL + 1ULL;
		b16[i] = (uint16_t)x;
		b32[i] = (uint32_t)(x >> 17);
	}
	uint64_t acc = leaf_sum_bytes(b8, 8);
	for (int i = 0; i < 4; i++)
		acc = (acc * 31ULL) ^ b16[i] ^ ((uint64_t)b32[i] << 16);
	return acc;
}

/* Recursion */
static int fib(int n)
{
	if (n <= 1)
		return n;
	return fib(n - 1) + fib(n - 2);
}

/* setjmp / longjmp */
static jmp_buf g_jb;
static void do_jump(int v)
{
	longjmp(g_jb, v);
}

static int test_setjmp(void)
{
	volatile int count = 0;
	int r = setjmp(g_jb);
	if (r < 3) {
		count = count + r + 1;
		do_jump(r + 1);
	}
	return count * 10 + r;
}

/* Regression: big frame (> 32752 bytes, big=1) + saves must keep Pass 1 == Pass 2 word count */
static int helper_add(int a, int b)
{
	return a * 3 + b;
}

static int test_big_frame(int x)
{
	unsigned char pad[36000];
	struct {
		int a, b, c, d;
	} tail;
	pad[0] = (unsigned char)x;
	pad[32700] = (unsigned char)(x + 7);
	pad[35999] = (unsigned char)(x + 13);
	tail.a = helper_add(x, 1) + helper_add(x + 2, 3);
	tail.b = helper_add(tail.a, pad[32700]);
	tail.c = tail.a + tail.b + pad[0];
	tail.d = tail.c ^ pad[35999];
	return tail.a + tail.b + tail.c + tail.d;
}

/* Regression: near-32KB frame (big=0) whose local+field offset crosses 32767 after adding 8*saves */
static int test_near_32k_frame(int x)
{
	unsigned char pad[32600];
	struct {
		int a, b, c, d, e, f, g, h;
	} tail;
	pad[0] = (unsigned char)x;
	pad[32599] = (unsigned char)(x + 5);
	tail.a = helper_add(x, helper_add(x + 1, helper_add(x + 2, helper_add(x + 3, 4))));
	tail.h = tail.a + pad[0] + pad[32599];
	return tail.a + tail.h;
}

/* Function placed AFTER big-frame functions to verify zero label shift */
static int after_big_frame(int a, int b)
{
	return (a ^ 0x5A5A) + b * 7;
}

/* A chain of blocks laid out against the order it runs in: the liveness of S at its end takes one round of the
   dataflow for each block to reach its start, past the 32 rounds opt-build-liveness does */
static volatile int g_hops;
#define HOP(i, j) S##i: g_hops++; goto S##j;
static int test_backward_chain(int a)
{
	int r, s = 3;
	if (a) r = 1; else r = 0;
	s = 7;
	if (r) goto S1;
	return s;
S40: return s * 100 + g_hops;
	HOP(39, 40) HOP(38, 39) HOP(37, 38) HOP(36, 37) HOP(35, 36) HOP(34, 35)
	HOP(33, 34) HOP(32, 33) HOP(31, 32) HOP(30, 31) HOP(29, 30) HOP(28, 29)
	HOP(27, 28) HOP(26, 27) HOP(25, 26) HOP(24, 25) HOP(23, 24) HOP(22, 23)
	HOP(21, 22) HOP(20, 21) HOP(19, 20) HOP(18, 19) HOP(17, 18) HOP(16, 17)
	HOP(15, 16) HOP(14, 15) HOP(13, 14) HOP(12, 13) HOP(11, 12) HOP(10, 11)
	HOP(9, 10) HOP(8, 9) HOP(7, 8) HOP(6, 7) HOP(5, 6) HOP(4, 5)
	HOP(3, 4) HOP(2, 3) HOP(1, 2)
}

/* Single-predecessor value-numbered load forwarding (opt-pass-dom-load-fwd):
   compare-then-copy diamond must reuse both loaded values without reloading,
   while intervening stores, volatile accesses, calls, atomics, width mismatches,
   and multi-predecessor merges must preserve reloads. */
__attribute__((noinline))
static int test_dom_load_fwd_diamond(const int *src, int *dst, size_t l, size_t mid, size_t r, size_t high)
{
	size_t o = 0;
	while (l < mid && r < high) {
		int x = src[l], y = src[r];
		if ((x > y) - (x < y) <= 0) {
			dst[o] = src[l];
			l++;
		} else {
			dst[o] = src[r];
			r++;
		}
		o++;
	}
	return (int)o;
}

__attribute__((noinline))
static int test_dom_load_fwd_alias(int *src, int *alias, size_t l, size_t r)
{
	int x = src[l], y = src[r];
	if ((x > y) - (x < y) <= 0) {
		*alias = 777;
		return src[l];
	} else {
		*alias = 888;
		return src[r];
	}
}

__attribute__((noinline))
static int test_dom_load_fwd_volatile(const volatile int *src, size_t l, size_t r)
{
	int x = src[l], y = src[r];
	if ((x > y) - (x < y) <= 0)
		return src[l] + 1;
	return src[r] + 2;
}

static void dom_bump(int *p) { *p += 100; }

__attribute__((noinline))
static int test_dom_load_fwd_call(int *src, int l, int r)
{
	if (src[l] <= src[r]) {
		dom_bump(&src[l]);
		return src[l];
	} else {
		dom_bump(&src[r]);
		return src[r];
	}
}

__attribute__((noinline))
static int test_dom_load_fwd_merge(int *src, int flag, int l, int r)
{
	int v = src[l];
	if (flag)
		src[l] = src[r] + 5;
	return v + src[l];
}

__attribute__((noinline))
static unsigned int test_dom_load_fwd_width(const unsigned int *src, int l, int r)
{
	const unsigned char *b = (const unsigned char *)src;
	if (src[l] <= src[r])
		return b[l * 4] + src[l];
	return b[r * 4] + src[r];
}

__attribute__((noinline))
static int test_dom_load_fwd_self_loop(int *src, int n)
{
	int acc = src[0];
	do {
		int v = src[0];
		acc += v;
		src[0] = v + 1;
		n--;
	} while (n > 0);
	return acc;
}

__attribute__((noinline))
static unsigned int test_dom_load_fwd_shift_edge(const unsigned int *src, uint64_t x)
{
	uint64_t a = (x << 63) >> 63;
	uint64_t b = (x * 2ULL) >> 1;
	unsigned int v0 = src[a & 1ULL];
	if (v0 > src[(b & 1ULL)])
		return v0 + src[((x << 63) >> 63) & 1ULL];
	return src[a & 1ULL] + src[((x * 2ULL) >> 1) & 1ULL];
}

static int test_dom_load_fwd(void)
{
	int a[4] = { 10, 30, 20, 40 };
	int dst[4] = { 0, 0, 0, 0 };
	int s = 0;
	s += test_dom_load_fwd_diamond(a, dst, 0, 2, 2, 4) * 1000 + dst[0] * 3 + dst[1] * 5 + dst[2] * 7;
	s += test_dom_load_fwd_alias(a, &a[1], 1, 2);
	a[1] = 10;
	s += test_dom_load_fwd_alias(a, &a[1], 0, 1);
	a[1] = 10;
	s += test_dom_load_fwd_volatile(a, 0, 1) + test_dom_load_fwd_volatile(a, 1, 2);
	s += test_dom_load_fwd_call(a, 0, 1) + test_dom_load_fwd_call(a, 1, 2);
	a[0] = 30; a[1] = 10;
	s += test_dom_load_fwd_merge(a, 1, 0, 1) + test_dom_load_fwd_merge(a, 0, 0, 1);
	unsigned int u[2] = { 0x12345678u, 0x9ABCDEF0u };
	s += (int)(test_dom_load_fwd_width(u, 0, 1) ^ test_dom_load_fwd_width(u, 1, 0));
	int loop_val = 5;
	s += test_dom_load_fwd_self_loop(&loop_val, 4);
	s += (int)(test_dom_load_fwd_shift_edge(u, 1ULL) ^ test_dom_load_fwd_shift_edge(u, 2ULL));
	return s;
}

int main(void)
{
	uint64_t r1 = leaf_arith(0x123456789ABCDEF0ULL, 0xFEDCBA9876543210ULL, -13);
	uint64_t r2 = leaf_arith(0x0000000100000007ULL, 0x8000000000000000ULL, -2147483647 - 1);
	int r3 = test_volatile_and_alias(19);
	int r4 = test_const_branches(7) + test_const_branches(-3);
	int r5 = test_short_circuit_and_cmpz(0x0000000500000000ULL);
	long r6 = test_lvn_struct_and_fp();
	uint64_t r7 = test_narrow_stores(0xCAFEBABE12345678ULL);
	int r8 = fib(14);
	int r9 = test_setjmp();
	int r10 = test_big_frame(11) + test_near_32k_frame(17) + after_big_frame(23, 29);
	int r11 = test_backward_chain(1);
	int r12 = test_backward_chain(0);
	int r13 = test_dom_load_fwd();
	printf("opt %llu %llu %d %d %d %ld %llu %d %d %d %d %d %d\n",
	       (unsigned long long)r1, (unsigned long long)r2,
	       r3, r4, r5, r6, (unsigned long long)r7, r8, r9, r10, r11, r12, r13);
	return 0;
}
