/* placecal.c - live host-silicon cost calibrator & multi-silicon placement probe.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Measures real host CPU micro-op latencies/throughputs, host RAM bandwidth, and
 * (when a Vulkan compute device is present) GPU compute dispatch overhead, barrier
 * latency, compute ALU throughput, and asymmetric host<->device transfer sweeps.
 *
 * Exports canonical declarative xspe Lisp cost forms directly consumable by:
 *   - src/core/passplan.lisp    (define-pass-host ... :engines ... :transfers ... :barriers ...)
 *   - src/core/gfx/bufplan.lisp (define-buffer-host ... :memories ... :rates ...)
 *   - src/core/cost.lisp        (defcostmodel ... :rows ...)
 *   - src/rec/place.lisp        (+place-k-ppm+, +place-dispatch-units+, +place-window-units+)
 * and zero-PII structured JSON ("xspe-silicon-cal-v1") compatible with Amberlith.
 *
 * Zero external shader compiler or link-time Vulkan library required:
 *   - Loads libvulkan dynamically at runtime (dlopen / LoadLibrary); gracefully falls
 *     back to CPU-only calibration on headless hosts without a Vulkan GPU.
 *   - Generates the two minimal SPIR-V 1.0 compute probes programmatically in C
 *     (or loads empty.spv / fadd.spv from --spv-dir when supplied).
 *
 * Usage:
 *   placecal [--format text|lisp|json|all] [--host-name SLUG]
 *            [--out-lisp FILE] [--out-json FILE] [--spv-dir DIR]
 *            [--dump-spv DIR] [--device IDX|SUBSTR] [--allow-cpu-vk]
 *            [--cpu-only] [--quick] [--mock]
 */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

#include <ctype.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <dlfcn.h>
#include <time.h>
#endif

#define VK_NO_PROTOTYPES
#if !defined(PLACECAL_FORCE_NO_VULKAN) && defined(__has_include)
#if __has_include(<vulkan/vulkan.h>)
#include <vulkan/vulkan.h>
#define PLACECAL_HAVE_VULKAN 1
#else
#define PLACECAL_HAVE_VULKAN 0
#endif
#else
#define PLACECAL_HAVE_VULKAN 0
#endif

#define PLACECAL_SCHEMA "xspe-silicon-cal-v1"
#define PLACECAL_SWEEP_N 6
#define PLACECAL_MEM_N 4
#define PLACECAL_CROSS_N 6

static const uint32_t SWEEP_KIB[PLACECAL_SWEEP_N] = { 4, 16, 64, 256, 1024, 4096 };
static const uint32_t MEM_KIB[PLACECAL_MEM_N] = { 4, 64, 1024, 16384 };
static const uint32_t CROSS_KIB[PLACECAL_CROSS_N] = { 0, 4, 16, 64, 256, 1024 };

/* ---- portable monotonic timer & sorting ---------------------------------------------------- */

static double now_sec(void)
{
#ifdef _WIN32
	static LARGE_INTEGER freq;
	LARGE_INTEGER c;
	if (!freq.QuadPart)
		QueryPerformanceFrequency(&freq);
	QueryPerformanceCounter(&c);
	return (double)c.QuadPart / (double)freq.QuadPart;
#else
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
#endif
}

static int cmp_double(const void *a, const void *b)
{
	double x = *(const double *)a, y = *(const double *)b;
	return (x < y) ? -1 : (x > y);
}

static double percentile(double *arr, size_t n, double p)
{
	size_t idx;
	if (n == 0)
		return 0.0;
	qsort(arr, n, sizeof(arr[0]), cmp_double);
	idx = (size_t)(p * (double)(n - 1) + 0.5);
	if (idx >= n)
		idx = n - 1;
	return arr[idx];
}

/* ---- calibration data structures ----------------------------------------------------------- */

typedef struct {
	const char *name;
	double lat_cyc;
	double rtp_cyc;
	double lat_ns;
	double rtp_ns;
} cpu_op_t;

typedef struct {
	uint32_t kib;
	double gb_s;
	double ns_per_kib;
} mem_pt_t;

typedef struct {
	uint32_t kib;
	double h2d_us;
	double d2h_us;
	double rt_us;
} xfer_pt_t;

typedef struct {
	double launch_us;
	double per_kib_us;
	double gb_s;
} xfer_fit_t;

typedef struct {
	uint32_t kib;
	uint64_t items_64op;   /* 64-FLOP invocations where GPU beats CPU */
	double total_ovh_us;
} cross_pt_t;

typedef struct {
	int is_mock;
	char host_slug[96];
	char cpu_isa[16];
	double cpu_ghz;

	/* CPU micro-ops: alu, imul, idiv, fp_add, fp_mul, fp_fma, simd_fadd */
	cpu_op_t ops[7];
	double cpu_scalar_gflops;
	double cpu_simd_gflops;

	/* CPU memory bandwidth sweep */
	mem_pt_t mem[PLACECAL_MEM_N];
	double cpu_dram_gb_s;
	double cpu_dram_ns_per_kib;

	/* GPU measurements */
	int gpu_present;
	int gpu_is_uma;
	char gpu_name[256];
	uint32_t gpu_vendor_id;
	uint32_t gpu_device_id;
	double gpu_ts_period_ns;
	uint32_t gpu_warp_width;

	double gpu_dispatch_us;
	double gpu_dispatch_p10_us;
	double gpu_dispatch_p90_us;
	double gpu_barrier_us;
	double gpu_warp_fadds_per_s;
	double gpu_gflops;

	xfer_pt_t xfer[PLACECAL_SWEEP_N];
	xfer_fit_t h2d_fit;
	xfer_fit_t d2h_fit;
	double win256_rt_us;

	/* Derived crossover & legacy place.lisp constants */
	cross_pt_t cross[PLACECAL_CROSS_N];
	uint64_t place_k_ppm;
	uint64_t place_dispatch_units;
	uint64_t place_window_units;

	/* Derived integer passplan costs (picoseconds per 64-op item / transfer / barrier) */
	uint64_t pp_cpu_item_ps;
	uint64_t pp_cpu_simd_item_ps;
	uint64_t pp_gpu_launch_ps;
	uint64_t pp_gpu_item_ps;
	uint64_t pp_gpu_barrier_ps;
	uint64_t pp_h2d_launch_ps;
	uint64_t pp_h2d_per_kib_ps;
	uint64_t pp_d2h_launch_ps;
	uint64_t pp_d2h_per_kib_ps;

	/* Derived bufplan rates (femtoseconds per byte / call) */
	uint64_t bp_cpu_copy_fs_b;
	uint64_t bp_h2d_fs_b;
	uint64_t bp_d2h_fs_b;
	uint64_t bp_dispatch_fs;
} cal_result_t;

/* ---- host slug & ISA detection ------------------------------------------------------------- */

static const char *detect_cpu_isa(void)
{
#if defined(__x86_64__) || defined(_M_X64) || defined(__i386__) || defined(_M_IX86)
	return "x86";
#elif defined(__aarch64__) || defined(_M_ARM64)
	return "a64";
#elif defined(__riscv) && (__riscv_xlen == 64)
	return "rv64";
#elif defined(__powerpc64__) || defined(__PPC64__)
	return "ppc";
#else
	return "generic";
#endif
}

static void sanitize_slug(const char *in, char *out, size_t cap)
{
	size_t j = 0;
	int prev_dash = 1;
	for (size_t i = 0; in && in[i] && j + 1 < cap; i++) {
		unsigned char c = (unsigned char)in[i];
		if (isalnum(c)) {
			out[j++] = (char)tolower(c);
			prev_dash = 0;
		} else if (!prev_dash && j + 1 < cap) {
			out[j++] = '-';
			prev_dash = 1;
		}
	}
	while (j > 0 && out[j - 1] == '-')
		j--;
	if (j == 0) {
		snprintf(out, cap, "host");
		return;
	}
	out[j] = '\0';
}

/* ---- portable CPU silicon micro-benchmarks ------------------------------------------------- */

static volatile uint64_t g_u64_sink = 0;
static volatile float g_f32_sink = 0.0f;
static volatile uint64_t g_div_val = 7;
static volatile uint64_t g_mul_val = 6364136223846793005ull;

static double bench_core_hz(int quick)
{
	uint64_t n = quick ? 24000000ull : 48000000ull;
	int reps = quick ? 5 : 9;
	double best = 0.0;
	for (int r = 0; r < reps; r++) {
		uint64_t x = 1;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\t"
				"add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0"
				: "+r"(x));
#elif defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\t"
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0"
				: "+r"(x));
#elif defined(__riscv) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\t"
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0"
				: "+r"(x));
#else
			x = x + 1u; x = x + 1u; x = x + 1u; x = x + 1u;
			x = x + 1u; x = x + 1u; x = x + 1u; x = x + 1u;
#endif
		}
		double dt = now_sec() - t0;
		g_u64_sink ^= x;
		if (dt > 0.0) {
			double hz = (double)n / dt;
			if (hz > best)
				best = hz;
		}
	}
	return best > 1e6 ? best : 3.0e9;
}

static void bench_cpu_alu(double ghz, int quick, cpu_op_t *out)
{
	uint64_t n = quick ? 40000000ull : 160000000ull;
	double best_lat = 1e9, best_tp = 1e9;
	for (int r = 0; r < 3; r++) {
		uint64_t x = 1;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\t"
				"add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0"
				: "+r"(x));
#elif (defined(__aarch64__) || defined(__riscv)) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\t"
				"add %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0\n\tadd %0, %0, %0"
				: "+r"(x));
#else
			x += 1u; x += 3u; x += 5u; x += 7u;
			x += 11u; x += 13u; x += 17u; x += 19u;
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= x;
		if (ns < best_lat)
			best_lat = ns;
	}
	for (int r = 0; r < 3; r++) {
		uint64_t a0 = 1, a1 = 2, a2 = 3, a3 = 4, a4 = 5, a5 = 6, a6 = 7, a7 = 8;
		uint64_t k = g_div_val | 1u;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
			a0 += k; a1 += k; a2 += k; a3 += k;
			a4 += k; a5 += k; a6 += k; a7 += k;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : "+r"(a0), "+r"(a1), "+r"(a2), "+r"(a3),
			                      "+r"(a4), "+r"(a5), "+r"(a6), "+r"(a7));
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= a0 ^ a1 ^ a2 ^ a3 ^ a4 ^ a5 ^ a6 ^ a7;
		if (ns < best_tp)
			best_tp = ns;
	}
	out->name = "alu";
	out->lat_ns = best_lat;
	out->rtp_ns = best_tp;
	out->lat_cyc = best_lat * ghz;
	out->rtp_cyc = best_tp * ghz;
}

static void bench_cpu_imul(double ghz, int quick, cpu_op_t *out)
{
	uint64_t n = quick ? 20000000ull : 80000000ull;
	uint64_t m = g_mul_val;
	double best_lat = 1e9, best_tp = 1e9;
	for (int r = 0; r < 3; r++) {
		uint64_t x = 1;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
#if defined(__x86_64__) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"imul %1, %0\n\timul %1, %0\n\timul %1, %0\n\timul %1, %0\n\t"
				"imul %1, %0\n\timul %1, %0\n\timul %1, %0\n\timul %1, %0"
				: "+r"(x) : "r"(m));
#elif defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
			__asm__ volatile(
				"mul %0, %0, %1\n\tmul %0, %0, %1\n\tmul %0, %0, %1\n\tmul %0, %0, %1\n\t"
				"mul %0, %0, %1\n\tmul %0, %0, %1\n\tmul %0, %0, %1\n\tmul %0, %0, %1"
				: "+r"(x) : "r"(m));
#else
			x = x * m;
			x = x * m;
			x = x * m;
			x = x * m;
			x = x * m;
			x = x * m;
			x = x * m;
			x = x * m;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : "+r"(x), "+r"(m));
#endif
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= x;
		if (ns < best_lat)
			best_lat = ns;
	}
	for (int r = 0; r < 3; r++) {
		uint64_t a0 = 1, a1 = 3, a2 = 5, a3 = 7, a4 = 9, a5 = 11, a6 = 13, a7 = 15;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
			a0 *= m; a1 *= m; a2 *= m; a3 *= m;
			a4 *= m; a5 *= m; a6 *= m; a7 *= m;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : "+r"(a0), "+r"(a1), "+r"(a2), "+r"(a3),
			                      "+r"(a4), "+r"(a5), "+r"(a6), "+r"(a7), "+r"(m));
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= a0 ^ a1 ^ a2 ^ a3 ^ a4 ^ a5 ^ a6 ^ a7;
		if (ns < best_tp)
			best_tp = ns;
	}
	out->name = "imul";
	out->lat_ns = best_lat;
	out->rtp_ns = best_tp;
	out->lat_cyc = best_lat * ghz;
	out->rtp_cyc = best_tp * ghz;
}

static void bench_cpu_idiv(double ghz, int quick, cpu_op_t *out)
{
	uint64_t n = quick ? 2000000ull : 12000000ull;
	double best_lat = 1e9, best_tp = 1e9;
	for (int r = 0; r < 3; r++) {
		uint64_t d = g_div_val | 3u;
		uint64_t x = 0x123456789abcdef1ull;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 4) {
			x = (x | 0x4000000000000000ull) / d;
			x = (x | 0x4000000000000000ull) / d;
			x = (x | 0x4000000000000000ull) / d;
			x = (x | 0x4000000000000000ull) / d;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : "+r"(x), "+r"(d));
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= x;
		if (ns < best_lat)
			best_lat = ns;
	}
	for (int r = 0; r < 3; r++) {
		uint64_t d = g_div_val | 3u;
		uint64_t a0 = 0x5111111111111111ull, a1 = 0x5222222222222222ull;
		uint64_t a2 = 0x5333333333333333ull, a3 = 0x5444444444444444ull;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 4) {
			a0 = (a0 | 0x4000000000000000ull) / d;
			a1 = (a1 | 0x4000000000000000ull) / d;
			a2 = (a2 | 0x4000000000000000ull) / d;
			a3 = (a3 | 0x4000000000000000ull) / d;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : "+r"(a0), "+r"(a1), "+r"(a2), "+r"(a3), "+r"(d));
#endif
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_u64_sink ^= a0 ^ a1 ^ a2 ^ a3;
		if (ns < best_tp)
			best_tp = ns;
	}
	out->name = "idiv";
	out->lat_ns = best_lat;
	out->rtp_ns = best_tp;
	out->lat_cyc = best_lat * ghz;
	out->rtp_cyc = best_tp * ghz;
}

#if (defined(__GNUC__) || defined(__clang__)) && \
    (defined(__x86_64__) || (defined(__i386__) && defined(__SSE__)))
#define PLACECAL_FP_CLOBBER1(v) __asm__ volatile("" : "+x"(v))
#define PLACECAL_FP_CLOBBER8(v0, v1, v2, v3, v4, v5, v6, v7) \
	__asm__ volatile("" : "+x"(v0), "+x"(v1), "+x"(v2), "+x"(v3), \
	                      "+x"(v4), "+x"(v5), "+x"(v6), "+x"(v7))
#elif (defined(__GNUC__) || defined(__clang__)) && defined(__aarch64__)
#define PLACECAL_FP_CLOBBER1(v) __asm__ volatile("" : "+w"(v))
#define PLACECAL_FP_CLOBBER8(v0, v1, v2, v3, v4, v5, v6, v7) \
	__asm__ volatile("" : "+w"(v0), "+w"(v1), "+w"(v2), "+w"(v3), \
	                      "+w"(v4), "+w"(v5), "+w"(v6), "+w"(v7))
#elif (defined(__GNUC__) || defined(__clang__)) && defined(__riscv) && defined(__riscv_flen)
#define PLACECAL_FP_CLOBBER1(v) __asm__ volatile("" : "+f"(v))
#define PLACECAL_FP_CLOBBER8(v0, v1, v2, v3, v4, v5, v6, v7) \
	__asm__ volatile("" : "+f"(v0), "+f"(v1), "+f"(v2), "+f"(v3), \
	                      "+f"(v4), "+f"(v5), "+f"(v6), "+f"(v7))
#elif defined(__GNUC__) || defined(__clang__)
#define PLACECAL_FP_CLOBBER1(v) __asm__ volatile("" : "+m"(v))
#define PLACECAL_FP_CLOBBER8(v0, v1, v2, v3, v4, v5, v6, v7) \
	__asm__ volatile("" : "+m"(v0), "+m"(v1), "+m"(v2), "+m"(v3), \
	                      "+m"(v4), "+m"(v5), "+m"(v6), "+m"(v7))
#else
#define PLACECAL_FP_CLOBBER1(v) ((void)(v))
#define PLACECAL_FP_CLOBBER8(v0, v1, v2, v3, v4, v5, v6, v7) \
	do { (void)(v0); (void)(v1); (void)(v2); (void)(v3); \
	     (void)(v4); (void)(v5); (void)(v6); (void)(v7); } while (0)
#endif

/* Use hardware fmaf() when the target has single-instruction FMA; on baseline
 * non-FMA builds (e.g. x86-64 without -mfma) avoid libm fmaf() call overhead
 * and fall back to unfused multiply-add (which measures fmul + fadd). */
#if defined(FP_FAST_FMAF) || defined(__FMA__) || defined(__aarch64__) || \
    (defined(__riscv) && defined(__riscv_flen))
#define PLACECAL_FMAF(x, m, a) fmaf((x), (m), (a))
#else
#define PLACECAL_FMAF(x, m, a) ((x) * (m) + (a))
#endif

static void bench_cpu_fp(double ghz, int quick, int kind, cpu_op_t *out)
{
	/* kind: 0 = fp-add, 1 = fp-mul, 2 = fp-fma (unfused fmul+fadd on non-FMA builds) */
	uint64_t n = quick ? 20000000ull : 80000000ull;
	volatile float va = 1e-6f, vm = 1.0000001f;
	float a = va, m = vm;
	double best_lat = 1e9, best_tp = 1e9;
	for (int r = 0; r < 3; r++) {
		float x = 1.0f;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
			if (kind == 0) {
				x += a; x += a; x += a; x += a;
				x += a; x += a; x += a; x += a;
			} else if (kind == 1) {
				x *= m; x *= m; x *= m; x *= m;
				x *= m; x *= m; x *= m; x *= m;
			} else {
				x = PLACECAL_FMAF(x, m, a); x = PLACECAL_FMAF(x, m, a);
				x = PLACECAL_FMAF(x, m, a); x = PLACECAL_FMAF(x, m, a);
				x = PLACECAL_FMAF(x, m, a); x = PLACECAL_FMAF(x, m, a);
				x = PLACECAL_FMAF(x, m, a); x = PLACECAL_FMAF(x, m, a);
			}
			PLACECAL_FP_CLOBBER1(x);
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_f32_sink += x;
		if (ns < best_lat)
			best_lat = ns;
	}
	for (int r = 0; r < 3; r++) {
		float x0 = 1.0f, x1 = 1.1f, x2 = 1.2f, x3 = 1.3f;
		float x4 = 1.4f, x5 = 1.5f, x6 = 1.6f, x7 = 1.7f;
		double t0 = now_sec();
		for (uint64_t i = 0; i < n; i += 8) {
			if (kind == 0) {
				x0 += a; x1 += a; x2 += a; x3 += a;
				x4 += a; x5 += a; x6 += a; x7 += a;
			} else if (kind == 1) {
				x0 *= m; x1 *= m; x2 *= m; x3 *= m;
				x4 *= m; x5 *= m; x6 *= m; x7 *= m;
			} else {
				x0 = PLACECAL_FMAF(x0, m, a); x1 = PLACECAL_FMAF(x1, m, a);
				x2 = PLACECAL_FMAF(x2, m, a); x3 = PLACECAL_FMAF(x3, m, a);
				x4 = PLACECAL_FMAF(x4, m, a); x5 = PLACECAL_FMAF(x5, m, a);
				x6 = PLACECAL_FMAF(x6, m, a); x7 = PLACECAL_FMAF(x7, m, a);
			}
			PLACECAL_FP_CLOBBER8(x0, x1, x2, x3, x4, x5, x6, x7);
		}
		double ns = (now_sec() - t0) * 1e9 / (double)n;
		g_f32_sink += x0 + x1 + x2 + x3 + x4 + x5 + x6 + x7;
		if (ns < best_tp)
			best_tp = ns;
	}
	out->name = (kind == 0) ? "fp-add" : (kind == 1) ? "fp-mul" : "fp-fma";
	out->lat_ns = best_lat;
	out->rtp_ns = best_tp;
	out->lat_cyc = best_lat * ghz;
	out->rtp_cyc = best_tp * ghz;
}

#ifdef _MSC_VER
#define PLACECAL_RESTRICT __restrict
#else
#define PLACECAL_RESTRICT restrict
#endif

static void bench_cpu_simd_fadd(double ghz, int quick, cpu_op_t *out, double *out_gflops)
{
	enum { LEN = 4096 };
	static float buf[LEN];
	for (int i = 0; i < LEN; i++)
		buf[i] = (float)i * 0.001f;
	uint64_t passes = quick ? 20000ull : 80000ull;
	volatile float va = 1e-5f;
	float a = va;
	double best_ns_per_elem = 1e9;
	for (int r = 0; r < 3; r++) {
		double t0 = now_sec();
		for (uint64_t p = 0; p < passes; p++) {
			float * PLACECAL_RESTRICT dst = buf;
			for (int i = 0; i < LEN; i++)
				dst[i] = dst[i] + a;
#if defined(__GNUC__) || defined(__clang__)
			__asm__ volatile("" : : "r"(dst) : "memory");
#endif
		}
		double dt = now_sec() - t0;
		double ns_elem = (dt * 1e9) / (double)(passes * (uint64_t)LEN);
		if (ns_elem < best_ns_per_elem)
			best_ns_per_elem = ns_elem;
	}
	g_f32_sink += buf[0] + buf[LEN - 1];
	/* Express SIMD row as 4-lane (128-bit) vector equivalent reciprocal throughput */
	out->name = "simd-fadd";
	out->lat_ns = best_ns_per_elem * 4.0;
	out->rtp_ns = best_ns_per_elem * 4.0;
	out->lat_cyc = out->lat_ns * ghz;
	out->rtp_cyc = out->rtp_ns * ghz;
	*out_gflops = best_ns_per_elem > 0.0 ? (1.0 / best_ns_per_elem) : 1.0;
}

static void bench_cpu_memcpy(int quick, mem_pt_t mem[PLACECAL_MEM_N])
{
	size_t max_bytes = (size_t)MEM_KIB[PLACECAL_MEM_N - 1] * 1024u;
	unsigned char *src = (unsigned char *)malloc(max_bytes);
	unsigned char *dst = (unsigned char *)malloc(max_bytes);
	if (!src || !dst) {
		fprintf(stderr, "placecal: out of memory allocating %zu bytes\n", max_bytes);
		exit(1);
	}
	memset(src, 0x5a, max_bytes);
	memset(dst, 0xa5, max_bytes);

	for (int s = 0; s < PLACECAL_MEM_N; s++) {
		size_t bytes = (size_t)MEM_KIB[s] * 1024u;
		uint64_t target_bytes = quick ? (128ull * 1024ull * 1024ull) : (512ull * 1024ull * 1024ull);
		uint64_t reps = target_bytes / bytes;
		if (reps < 8)
			reps = 8;
		if (reps > 65536)
			reps = 65536;
		memcpy(dst, src, bytes); /* warm */
		double best_dt = 1e9;
		for (int t = 0; t < 3; t++) {
			double t0 = now_sec();
			for (uint64_t i = 0; i < reps; i++) {
				memcpy(dst, src, bytes);
				dst[0] ^= (unsigned char)i;
#if defined(__GNUC__) || defined(__clang__)
				__asm__ volatile("" : : "r"(dst) : "memory");
#endif
			}
			double dt = now_sec() - t0;
			if (dt < best_dt)
				best_dt = dt;
		}
		g_u64_sink ^= dst[0] ^ dst[bytes - 1];
		double total_b = (double)bytes * (double)reps;
		double gb_s = (best_dt > 0.0) ? (total_b / best_dt / 1e9) : 10.0;
		mem[s].kib = MEM_KIB[s];
		mem[s].gb_s = gb_s;
		mem[s].ns_per_kib = (1024.0 / gb_s);
	}
	free(src);
	free(dst);
}

/* ---- programmatic SPIR-V 1.0 compute shader builders (zero glslc required) ----------------- */

typedef struct {
	uint32_t *w;
	size_t n;
	size_t cap;
} spv_buf_t;

static void spv_push(spv_buf_t *b, uint32_t v)
{
	if (b->n == b->cap) {
		size_t ncap = b->cap ? b->cap * 2 : 256;
		uint32_t *nw = (uint32_t *)realloc(b->w, ncap * sizeof(uint32_t));
		if (!nw) {
			fprintf(stderr, "placecal: out of memory in SPIR-V builder\n");
			exit(1);
		}
		b->w = nw;
		b->cap = ncap;
	}
	b->w[b->n++] = v;
}

static void spv_op(spv_buf_t *b, uint16_t opcode, uint16_t wc)
{
	spv_push(b, ((uint32_t)wc << 16) | (uint32_t)opcode);
}

static void spv_begin(spv_buf_t *b, uint32_t bound)
{
	b->w = NULL;
	b->n = 0;
	b->cap = 0;
	spv_push(b, 0x07230203u); /* SPIR-V magic */
	spv_push(b, 0x00010000u); /* Version 1.0 */
	spv_push(b, 0u);          /* Generator */
	spv_push(b, bound);       /* Bound */
	spv_push(b, 0u);          /* Schema */
}

/* Minimal SPIR-V 1.0 compute shader equivalent to tools/placecal/empty.comp:
 *   layout(local_size_x = 1) in;
 *   layout(std430, set = 0, binding = 0) buffer Out { float o[]; };
 *   void main() { o[0] = 1.0; }
 */
static uint32_t *build_empty_spv(size_t *out_bytes)
{
	spv_buf_t b;
	enum {
		ID_VOID = 1, ID_FN_TY, ID_MAIN, ID_ENTRY,
		ID_F32, ID_RARR, ID_BUF_ST, ID_PTR_BUF, ID_BUF_VAR,
		ID_I32, ID_I32_0, ID_F32_1, ID_PTR_F32, ID_AC
	};
	spv_begin(&b, 16);

	/* OpCapability Shader (17, 1) */
	spv_op(&b, 17, 2); spv_push(&b, 1);
	/* OpMemoryModel Logical GLSL450 (14, 0, 1) */
	spv_op(&b, 14, 3); spv_push(&b, 0); spv_push(&b, 1);
	/* OpEntryPoint GLCompute %main "main" (15, 5, ID_MAIN, "main\0...") */
	spv_op(&b, 15, 5); spv_push(&b, 5); spv_push(&b, ID_MAIN);
	spv_push(&b, 0x6e69616du); /* "main" */
	spv_push(&b, 0u);          /* "\0" */
	/* OpExecutionMode %main LocalSize 1 1 1 (16, ID_MAIN, 17, 1, 1, 1) */
	spv_op(&b, 16, 6); spv_push(&b, ID_MAIN); spv_push(&b, 17);
	spv_push(&b, 1); spv_push(&b, 1); spv_push(&b, 1);

	/* Decorations */
	/* OpDecorate %rarr ArrayStride 4 (71, ID, 6, 4) */
	spv_op(&b, 71, 4); spv_push(&b, ID_RARR); spv_push(&b, 6); spv_push(&b, 4);
	/* OpDecorate %buf_st BufferBlock (71, ID, 3) */
	spv_op(&b, 71, 3); spv_push(&b, ID_BUF_ST); spv_push(&b, 3);
	/* OpMemberDecorate %buf_st 0 Offset 0 (72, ID, 0, 35, 0) */
	spv_op(&b, 72, 5); spv_push(&b, ID_BUF_ST); spv_push(&b, 0); spv_push(&b, 35); spv_push(&b, 0);
	/* OpDecorate %buf_var DescriptorSet 0 (71, ID, 34, 0) */
	spv_op(&b, 71, 4); spv_push(&b, ID_BUF_VAR); spv_push(&b, 34); spv_push(&b, 0);
	/* OpDecorate %buf_var Binding 0 (71, ID, 33, 0) */
	spv_op(&b, 71, 4); spv_push(&b, ID_BUF_VAR); spv_push(&b, 33); spv_push(&b, 0);

	/* Types & Constants */
	spv_op(&b, 19, 2); spv_push(&b, ID_VOID);                                     /* OpTypeVoid */
	spv_op(&b, 33, 3); spv_push(&b, ID_FN_TY); spv_push(&b, ID_VOID);             /* OpTypeFunction */
	spv_op(&b, 22, 3); spv_push(&b, ID_F32); spv_push(&b, 32);                    /* OpTypeFloat 32 */
	spv_op(&b, 29, 3); spv_push(&b, ID_RARR); spv_push(&b, ID_F32);               /* OpTypeRuntimeArray */
	spv_op(&b, 30, 3); spv_push(&b, ID_BUF_ST); spv_push(&b, ID_RARR);            /* OpTypeStruct */
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_BUF); spv_push(&b, 2); spv_push(&b, ID_BUF_ST); /* Uniform */
	spv_op(&b, 59, 4); spv_push(&b, ID_PTR_BUF); spv_push(&b, ID_BUF_VAR); spv_push(&b, 2);
	spv_op(&b, 21, 4); spv_push(&b, ID_I32); spv_push(&b, 32); spv_push(&b, 1);   /* OpTypeInt 32 1 */
	spv_op(&b, 43, 4); spv_push(&b, ID_I32); spv_push(&b, ID_I32_0); spv_push(&b, 0);
	spv_op(&b, 43, 4); spv_push(&b, ID_F32); spv_push(&b, ID_F32_1); spv_push(&b, 0x3f800000u); /* 1.0f */
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_F32); spv_push(&b, 2); spv_push(&b, ID_F32);

	/* Function main */
	spv_op(&b, 54, 5); spv_push(&b, ID_VOID); spv_push(&b, ID_MAIN); spv_push(&b, 0); spv_push(&b, ID_FN_TY);
	spv_op(&b, 248, 2); spv_push(&b, ID_ENTRY);
	spv_op(&b, 65, 6); spv_push(&b, ID_PTR_F32); spv_push(&b, ID_AC);
	spv_push(&b, ID_BUF_VAR); spv_push(&b, ID_I32_0); spv_push(&b, ID_I32_0);
	spv_op(&b, 62, 3); spv_push(&b, ID_AC); spv_push(&b, ID_F32_1);               /* OpStore */
	spv_op(&b, 253, 1);                                                            /* OpReturn */
	spv_op(&b, 56, 1);                                                             /* OpFunctionEnd */

	*out_bytes = b.n * sizeof(uint32_t);
	return b.w;
}

/* Minimal SPIR-V 1.0 compute shader equivalent to tools/placecal/fadd.comp:
 *   layout(local_size_x = 64) in;
 *   layout(std430, set = 0, binding = 0) buffer Out { float o[]; };
 *   layout(push_constant) uniform P { float a; float b; uint iter; } p;
 *   8 independent FP32 FADD chains per invocation, p.iter iterations.
 */
static uint32_t *build_fadd_spv(size_t *out_bytes)
{
	spv_buf_t b;
	enum {
		ID_VOID = 1, ID_FN_TY, ID_MAIN,
		ID_U32, ID_V3U32, ID_PTR_IN_V3, ID_GID_VAR, ID_PTR_IN_U32,
		ID_I32, ID_I32_0, ID_I32_1, ID_I32_2, ID_U32_0, ID_U32_1, ID_BOOL,
		ID_F32, ID_F1, ID_F2, ID_F3, ID_F4, ID_F5, ID_F6, ID_F7,
		ID_PC_ST, ID_PTR_PC_ST, ID_PC_VAR, ID_PTR_PC_F32, ID_PTR_PC_U32,
		ID_RARR, ID_BUF_ST, ID_PTR_BUF, ID_BUF_VAR, ID_PTR_BUF_F32,
		/* Labels */
		ID_L_ENTRY, ID_L_HEAD, ID_L_BODY, ID_L_MERGE,
		/* Entry values */
		ID_GID_PTR, ID_GID, ID_X0_I, ID_X1_I, ID_X2_I, ID_X3_I,
		ID_X4_I, ID_X5_I, ID_X6_I, ID_X7_I,
		ID_PA_PTR, ID_PA, ID_PB_PTR, ID_PB, ID_ITER_PTR, ID_ITER,
		/* Loop Phis */
		ID_K, ID_P0, ID_P1, ID_P2, ID_P3, ID_P4, ID_P5, ID_P6, ID_P7,
		ID_CMP,
		/* Loop Body */
		ID_N0, ID_N1, ID_N2, ID_N3, ID_N4, ID_N5, ID_N6, ID_N7, ID_K1,
		/* Epilogue sums & store */
		ID_S0, ID_S1, ID_S2, ID_S3, ID_S4, ID_S5, ID_S6, ID_OUT_PTR,
		ID_BOUND
	};
	const uint32_t fbits[7] = {
		0x3f800000u, 0x40000000u, 0x40400000u, 0x40800000u,
		0x40a00000u, 0x40c00000u, 0x40e00000u
	};
	spv_begin(&b, ID_BOUND);

	/* Capability, MemoryModel, EntryPoint, ExecutionMode */
	spv_op(&b, 17, 2); spv_push(&b, 1); /* Shader */
	spv_op(&b, 14, 3); spv_push(&b, 0); spv_push(&b, 1); /* Logical GLSL450 */
	spv_op(&b, 15, 6); spv_push(&b, 5); spv_push(&b, ID_MAIN);
	spv_push(&b, 0x6e69616du); spv_push(&b, 0u); spv_push(&b, ID_GID_VAR);
	spv_op(&b, 16, 6); spv_push(&b, ID_MAIN); spv_push(&b, 17);
	spv_push(&b, 64); spv_push(&b, 1); spv_push(&b, 1); /* LocalSize 64 1 1 */

	/* Decorations */
	spv_op(&b, 71, 4); spv_push(&b, ID_GID_VAR); spv_push(&b, 11); spv_push(&b, 28); /* BuiltIn GlobalInvocationId */
	spv_op(&b, 71, 3); spv_push(&b, ID_PC_ST); spv_push(&b, 2); /* Block */
	spv_op(&b, 72, 5); spv_push(&b, ID_PC_ST); spv_push(&b, 0); spv_push(&b, 35); spv_push(&b, 0);
	spv_op(&b, 72, 5); spv_push(&b, ID_PC_ST); spv_push(&b, 1); spv_push(&b, 35); spv_push(&b, 4);
	spv_op(&b, 72, 5); spv_push(&b, ID_PC_ST); spv_push(&b, 2); spv_push(&b, 35); spv_push(&b, 8);
	spv_op(&b, 71, 4); spv_push(&b, ID_RARR); spv_push(&b, 6); spv_push(&b, 4); /* ArrayStride 4 */
	spv_op(&b, 71, 3); spv_push(&b, ID_BUF_ST); spv_push(&b, 3); /* BufferBlock */
	spv_op(&b, 72, 5); spv_push(&b, ID_BUF_ST); spv_push(&b, 0); spv_push(&b, 35); spv_push(&b, 0);
	spv_op(&b, 71, 4); spv_push(&b, ID_BUF_VAR); spv_push(&b, 34); spv_push(&b, 0); /* DescriptorSet 0 */
	spv_op(&b, 71, 4); spv_push(&b, ID_BUF_VAR); spv_push(&b, 33); spv_push(&b, 0); /* Binding 0 */

	/* Types & Constants */
	spv_op(&b, 19, 2); spv_push(&b, ID_VOID);
	spv_op(&b, 33, 3); spv_push(&b, ID_FN_TY); spv_push(&b, ID_VOID);
	spv_op(&b, 21, 4); spv_push(&b, ID_U32); spv_push(&b, 32); spv_push(&b, 0);
	spv_op(&b, 23, 4); spv_push(&b, ID_V3U32); spv_push(&b, ID_U32); spv_push(&b, 3);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_IN_V3); spv_push(&b, 1); spv_push(&b, ID_V3U32); /* Input=1 */
	spv_op(&b, 59, 4); spv_push(&b, ID_PTR_IN_V3); spv_push(&b, ID_GID_VAR); spv_push(&b, 1);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_IN_U32); spv_push(&b, 1); spv_push(&b, ID_U32);
	spv_op(&b, 21, 4); spv_push(&b, ID_I32); spv_push(&b, 32); spv_push(&b, 1);
	spv_op(&b, 43, 4); spv_push(&b, ID_I32); spv_push(&b, ID_I32_0); spv_push(&b, 0);
	spv_op(&b, 43, 4); spv_push(&b, ID_I32); spv_push(&b, ID_I32_1); spv_push(&b, 1);
	spv_op(&b, 43, 4); spv_push(&b, ID_I32); spv_push(&b, ID_I32_2); spv_push(&b, 2);
	spv_op(&b, 43, 4); spv_push(&b, ID_U32); spv_push(&b, ID_U32_0); spv_push(&b, 0);
	spv_op(&b, 43, 4); spv_push(&b, ID_U32); spv_push(&b, ID_U32_1); spv_push(&b, 1);
	spv_op(&b, 20, 2); spv_push(&b, ID_BOOL);
	spv_op(&b, 22, 3); spv_push(&b, ID_F32); spv_push(&b, 32);
	for (int i = 0; i < 7; i++) {
		spv_op(&b, 43, 4); spv_push(&b, ID_F32); spv_push(&b, (uint32_t)(ID_F1 + i)); spv_push(&b, fbits[i]);
	}
	/* PushConstant struct { float a, b; uint iter; } (StorageClass PushConstant = 9) */
	spv_op(&b, 30, 5); spv_push(&b, ID_PC_ST); spv_push(&b, ID_F32); spv_push(&b, ID_F32); spv_push(&b, ID_U32);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_PC_ST); spv_push(&b, 9); spv_push(&b, ID_PC_ST);
	spv_op(&b, 59, 4); spv_push(&b, ID_PTR_PC_ST); spv_push(&b, ID_PC_VAR); spv_push(&b, 9);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_PC_F32); spv_push(&b, 9); spv_push(&b, ID_F32);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_PC_U32); spv_push(&b, 9); spv_push(&b, ID_U32);
	/* SSBO Out { float o[]; } (StorageClass Uniform = 2) */
	spv_op(&b, 29, 3); spv_push(&b, ID_RARR); spv_push(&b, ID_F32);
	spv_op(&b, 30, 3); spv_push(&b, ID_BUF_ST); spv_push(&b, ID_RARR);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_BUF); spv_push(&b, 2); spv_push(&b, ID_BUF_ST);
	spv_op(&b, 59, 4); spv_push(&b, ID_PTR_BUF); spv_push(&b, ID_BUF_VAR); spv_push(&b, 2);
	spv_op(&b, 32, 4); spv_push(&b, ID_PTR_BUF_F32); spv_push(&b, 2); spv_push(&b, ID_F32);

	/* Function main */
	spv_op(&b, 54, 5); spv_push(&b, ID_VOID); spv_push(&b, ID_MAIN); spv_push(&b, 0); spv_push(&b, ID_FN_TY);
	spv_op(&b, 248, 2); spv_push(&b, ID_L_ENTRY);

	/* Load gid.x and convert to float */
	spv_op(&b, 65, 5); spv_push(&b, ID_PTR_IN_U32); spv_push(&b, ID_GID_PTR); spv_push(&b, ID_GID_VAR); spv_push(&b, ID_U32_0);
	spv_op(&b, 61, 4); spv_push(&b, ID_U32); spv_push(&b, ID_GID); spv_push(&b, ID_GID_PTR);
	spv_op(&b, 112, 4); spv_push(&b, ID_F32); spv_push(&b, ID_X0_I); spv_push(&b, ID_GID); /* OpConvertUToF */
	for (int i = 0; i < 7; i++) {
		spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, (uint32_t)(ID_X1_I + i));
		spv_push(&b, ID_X0_I); spv_push(&b, (uint32_t)(ID_F1 + i)); /* OpFAdd */
	}
	/* Hoist push constants a, b, iter out of loop */
	spv_op(&b, 65, 5); spv_push(&b, ID_PTR_PC_F32); spv_push(&b, ID_PA_PTR); spv_push(&b, ID_PC_VAR); spv_push(&b, ID_I32_0);
	spv_op(&b, 61, 4); spv_push(&b, ID_F32); spv_push(&b, ID_PA); spv_push(&b, ID_PA_PTR);
	spv_op(&b, 65, 5); spv_push(&b, ID_PTR_PC_F32); spv_push(&b, ID_PB_PTR); spv_push(&b, ID_PC_VAR); spv_push(&b, ID_I32_1);
	spv_op(&b, 61, 4); spv_push(&b, ID_F32); spv_push(&b, ID_PB); spv_push(&b, ID_PB_PTR);
	spv_op(&b, 65, 5); spv_push(&b, ID_PTR_PC_U32); spv_push(&b, ID_ITER_PTR); spv_push(&b, ID_PC_VAR); spv_push(&b, ID_I32_2);
	spv_op(&b, 61, 4); spv_push(&b, ID_U32); spv_push(&b, ID_ITER); spv_push(&b, ID_ITER_PTR);
	spv_op(&b, 249, 2); spv_push(&b, ID_L_HEAD); /* OpBranch */

	/* Loop Header */
	spv_op(&b, 248, 2); spv_push(&b, ID_L_HEAD);
	spv_op(&b, 245, 7); spv_push(&b, ID_U32); spv_push(&b, ID_K);
	spv_push(&b, ID_U32_0); spv_push(&b, ID_L_ENTRY); spv_push(&b, ID_K1); spv_push(&b, ID_L_BODY);
	for (int i = 0; i < 8; i++) {
		spv_op(&b, 245, 7); spv_push(&b, ID_F32); spv_push(&b, (uint32_t)(ID_P0 + i));
		spv_push(&b, (uint32_t)(ID_X0_I + i)); spv_push(&b, ID_L_ENTRY);
		spv_push(&b, (uint32_t)(ID_N0 + i)); spv_push(&b, ID_L_BODY);
	}
	spv_op(&b, 176, 5); spv_push(&b, ID_BOOL); spv_push(&b, ID_CMP); spv_push(&b, ID_K); spv_push(&b, ID_ITER); /* OpULessThan */
	spv_op(&b, 246, 4); spv_push(&b, ID_L_MERGE); spv_push(&b, ID_L_BODY); spv_push(&b, 0); /* OpLoopMerge */
	spv_op(&b, 250, 4); spv_push(&b, ID_CMP); spv_push(&b, ID_L_BODY); spv_push(&b, ID_L_MERGE); /* OpBranchConditional */

	/* Loop Body */
	spv_op(&b, 248, 2); spv_push(&b, ID_L_BODY);
	for (int i = 0; i < 8; i++) {
		spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, (uint32_t)(ID_N0 + i));
		spv_push(&b, (uint32_t)(ID_P0 + i)); spv_push(&b, (i & 1) ? ID_PB : ID_PA);
	}
	spv_op(&b, 128, 5); spv_push(&b, ID_U32); spv_push(&b, ID_K1); spv_push(&b, ID_K); spv_push(&b, ID_U32_1); /* OpIAdd */
	spv_op(&b, 249, 2); spv_push(&b, ID_L_HEAD);

	/* Merge & Store */
	spv_op(&b, 248, 2); spv_push(&b, ID_L_MERGE);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S0); spv_push(&b, ID_P0); spv_push(&b, ID_P1);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S1); spv_push(&b, ID_S0); spv_push(&b, ID_P2);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S2); spv_push(&b, ID_S1); spv_push(&b, ID_P3);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S3); spv_push(&b, ID_S2); spv_push(&b, ID_P4);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S4); spv_push(&b, ID_S3); spv_push(&b, ID_P5);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S5); spv_push(&b, ID_S4); spv_push(&b, ID_P6);
	spv_op(&b, 129, 5); spv_push(&b, ID_F32); spv_push(&b, ID_S6); spv_push(&b, ID_S5); spv_push(&b, ID_P7);
	spv_op(&b, 65, 6); spv_push(&b, ID_PTR_BUF_F32); spv_push(&b, ID_OUT_PTR);
	spv_push(&b, ID_BUF_VAR); spv_push(&b, ID_I32_0); spv_push(&b, ID_GID);
	spv_op(&b, 62, 3); spv_push(&b, ID_OUT_PTR); spv_push(&b, ID_S6);
	spv_op(&b, 253, 1);
	spv_op(&b, 56, 1);

	*out_bytes = b.n * sizeof(uint32_t);
	return b.w;
}

#if PLACECAL_HAVE_VULKAN
static void *slurp_file(const char *path, size_t *out_n)
{
	FILE *f = fopen(path, "rb");
	long sz;
	void *p;
	if (!f)
		return NULL;
	if (fseek(f, 0, SEEK_END) != 0 || (sz = ftell(f)) <= 0) {
		fclose(f);
		return NULL;
	}
	fseek(f, 0, SEEK_SET);
	p = malloc((size_t)sz);
	if (!p || fread(p, 1, (size_t)sz, f) != (size_t)sz) {
		free(p);
		fclose(f);
		return NULL;
	}
	fclose(f);
	*out_n = (size_t)sz;
	return p;
}
#endif

/* ---- robust Theil-Sen median-slope linear fit (y = launch + slope * x) --------------------- */

static void fit_transfer(const xfer_pt_t *pts, int is_d2h, xfer_fit_t *out)
{
	double slopes[PLACECAL_SWEEP_N * PLACECAL_SWEEP_N];
	double intercepts[PLACECAL_SWEEP_N];
	size_t ns = 0;
	for (int i = 0; i < PLACECAL_SWEEP_N; i++) {
		double xi = (double)pts[i].kib;
		double yi = is_d2h ? pts[i].d2h_us : pts[i].h2d_us;
		for (int j = i + 1; j < PLACECAL_SWEEP_N; j++) {
			double xj = (double)pts[j].kib;
			double yj = is_d2h ? pts[j].d2h_us : pts[j].h2d_us;
			if (xj > xi && yj > yi)
				slopes[ns++] = (yj - yi) / (xj - xi);
		}
	}
	double slope = (ns > 0) ? percentile(slopes, ns, 0.50) : 0.1;
	if (slope < 0.001)
		slope = 0.001;
	for (int i = 0; i < PLACECAL_SWEEP_N; i++) {
		double xi = (double)pts[i].kib;
		double yi = is_d2h ? pts[i].d2h_us : pts[i].h2d_us;
		intercepts[i] = yi - slope * xi;
	}
	double intercept = percentile(intercepts, PLACECAL_SWEEP_N, 0.25);
	if (intercept < 0.0)
		intercept = 0.0;
	out->launch_us = intercept;
	out->per_kib_us = slope;
	/* GB/s = (1024 B / (slope * 1e-6 s)) / 1e9 = 1.024 / slope */
	out->gb_s = 1.024 / slope;
}

/* ---- dynamic Vulkan GPU probes ------------------------------------------------------------- */

#if PLACECAL_HAVE_VULKAN

typedef struct {
#ifdef _WIN32
	HMODULE lib;
#else
	void *lib;
#endif
	PFN_vkGetInstanceProcAddr p_GetInstanceProcAddr;
	PFN_vkCreateInstance p_CreateInstance;
	PFN_vkDestroyInstance p_DestroyInstance;
	PFN_vkEnumeratePhysicalDevices p_EnumeratePhysicalDevices;
	PFN_vkGetPhysicalDeviceProperties p_GetPhysicalDeviceProperties;
	PFN_vkGetPhysicalDeviceMemoryProperties p_GetPhysicalDeviceMemoryProperties;
	PFN_vkGetPhysicalDeviceQueueFamilyProperties p_GetPhysicalDeviceQueueFamilyProperties;
	PFN_vkCreateDevice p_CreateDevice;
	PFN_vkDestroyDevice p_DestroyDevice;
	PFN_vkGetDeviceProcAddr p_GetDeviceProcAddr;
	PFN_vkGetDeviceQueue p_GetDeviceQueue;
	PFN_vkCreateCommandPool p_CreateCommandPool;
	PFN_vkDestroyCommandPool p_DestroyCommandPool;
	PFN_vkAllocateCommandBuffers p_AllocateCommandBuffers;
	PFN_vkBeginCommandBuffer p_BeginCommandBuffer;
	PFN_vkEndCommandBuffer p_EndCommandBuffer;
	PFN_vkCreateFence p_CreateFence;
	PFN_vkDestroyFence p_DestroyFence;
	PFN_vkWaitForFences p_WaitForFences;
	PFN_vkResetFences p_ResetFences;
	PFN_vkQueueSubmit p_QueueSubmit;
	PFN_vkDeviceWaitIdle p_DeviceWaitIdle;
	PFN_vkCreateBuffer p_CreateBuffer;
	PFN_vkDestroyBuffer p_DestroyBuffer;
	PFN_vkGetBufferMemoryRequirements p_GetBufferMemoryRequirements;
	PFN_vkAllocateMemory p_AllocateMemory;
	PFN_vkFreeMemory p_FreeMemory;
	PFN_vkBindBufferMemory p_BindBufferMemory;
	PFN_vkMapMemory p_MapMemory;
	PFN_vkUnmapMemory p_UnmapMemory;
	PFN_vkCreateShaderModule p_CreateShaderModule;
	PFN_vkDestroyShaderModule p_DestroyShaderModule;
	PFN_vkCreateDescriptorSetLayout p_CreateDescriptorSetLayout;
	PFN_vkDestroyDescriptorSetLayout p_DestroyDescriptorSetLayout;
	PFN_vkCreatePipelineLayout p_CreatePipelineLayout;
	PFN_vkDestroyPipelineLayout p_DestroyPipelineLayout;
	PFN_vkCreateComputePipelines p_CreateComputePipelines;
	PFN_vkDestroyPipeline p_DestroyPipeline;
	PFN_vkCreateDescriptorPool p_CreateDescriptorPool;
	PFN_vkDestroyDescriptorPool p_DestroyDescriptorPool;
	PFN_vkAllocateDescriptorSets p_AllocateDescriptorSets;
	PFN_vkUpdateDescriptorSets p_UpdateDescriptorSets;
	PFN_vkCreateQueryPool p_CreateQueryPool;
	PFN_vkDestroyQueryPool p_DestroyQueryPool;
	PFN_vkGetQueryPoolResults p_GetQueryPoolResults;
	PFN_vkCmdResetQueryPool p_CmdResetQueryPool;
	PFN_vkCmdWriteTimestamp p_CmdWriteTimestamp;
	PFN_vkCmdBindPipeline p_CmdBindPipeline;
	PFN_vkCmdBindDescriptorSets p_CmdBindDescriptorSets;
	PFN_vkCmdPushConstants p_CmdPushConstants;
	PFN_vkCmdDispatch p_CmdDispatch;
	PFN_vkCmdCopyBuffer p_CmdCopyBuffer;
	PFN_vkCmdPipelineBarrier p_CmdPipelineBarrier;

	VkInstance inst;
	VkPhysicalDevice pd;
	VkDevice dev;
	VkQueue queue;
	uint32_t family;
	VkCommandPool cpool;
	VkFence fence;
} vk_ctx_t;

static int vk_open_loader(vk_ctx_t *v)
{
	memset(v, 0, sizeof(*v));
#ifdef _WIN32
	v->lib = LoadLibraryA("vulkan-1.dll");
	if (!v->lib)
		return 0;
	v->p_GetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)(void *)GetProcAddress(v->lib, "vkGetInstanceProcAddr");
#elif defined(__APPLE__)
	const char *names[] = { "libvulkan.1.dylib", "libvulkan.dylib", "libMoltenVK.dylib", NULL };
	for (int i = 0; names[i] && !v->lib; i++)
		v->lib = dlopen(names[i], RTLD_NOW | RTLD_LOCAL);
	if (!v->lib)
		return 0;
	v->p_GetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)dlsym(v->lib, "vkGetInstanceProcAddr");
#else
	const char *names[] = { "libvulkan.so.1", "libvulkan.so", NULL };
	for (int i = 0; names[i] && !v->lib; i++)
		v->lib = dlopen(names[i], RTLD_NOW | RTLD_LOCAL);
	if (!v->lib)
		return 0;
	v->p_GetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)dlsym(v->lib, "vkGetInstanceProcAddr");
#endif
	if (!v->p_GetInstanceProcAddr)
		return 0;
	v->p_CreateInstance = (PFN_vkCreateInstance)v->p_GetInstanceProcAddr(VK_NULL_HANDLE, "vkCreateInstance");
	return v->p_CreateInstance != NULL;
}

#define VK_LOAD_INST(v, fn) do { (v)->p_##fn = (PFN_vk##fn)(v)->p_GetInstanceProcAddr((v)->inst, "vk" #fn); \
	if (!(v)->p_##fn) return 0; } while (0)
#define VK_LOAD_DEV(v, fn) do { (v)->p_##fn = (PFN_vk##fn)(v)->p_GetDeviceProcAddr((v)->dev, "vk" #fn); \
	if (!(v)->p_##fn) return 0; } while (0)

typedef struct {
	VkBuffer b;
	VkDeviceMemory m;
	void *map;
} vk_buf_t;

static int vk_memtype(vk_ctx_t *v, uint32_t bits, VkMemoryPropertyFlags want, uint32_t *out)
{
	VkPhysicalDeviceMemoryProperties mp;
	v->p_GetPhysicalDeviceMemoryProperties(v->pd, &mp);
	for (uint32_t i = 0; i < mp.memoryTypeCount; i++) {
		if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & want) == want) {
			*out = i;
			return 1;
		}
	}
	return 0;
}

static int vk_mkbuf(vk_ctx_t *v, VkDeviceSize sz, VkBufferUsageFlags use, VkMemoryPropertyFlags props, vk_buf_t *out)
{
	memset(out, 0, sizeof(*out));
	VkBufferCreateInfo bi = { .sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = sz, .usage = use };
	if (v->p_CreateBuffer(v->dev, &bi, NULL, &out->b) != VK_SUCCESS)
		return 0;
	VkMemoryRequirements mr;
	v->p_GetBufferMemoryRequirements(v->dev, out->b, &mr);
	uint32_t mt = 0;
	if (!vk_memtype(v, mr.memoryTypeBits, props, &mt)) {
		v->p_DestroyBuffer(v->dev, out->b, NULL);
		out->b = VK_NULL_HANDLE;
		return 0;
	}
	VkMemoryAllocateInfo ai = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
	                            .allocationSize = mr.size, .memoryTypeIndex = mt };
	if (v->p_AllocateMemory(v->dev, &ai, NULL, &out->m) != VK_SUCCESS) {
		v->p_DestroyBuffer(v->dev, out->b, NULL);
		out->b = VK_NULL_HANDLE;
		return 0;
	}
	if (v->p_BindBufferMemory(v->dev, out->b, out->m, 0) != VK_SUCCESS) {
		v->p_FreeMemory(v->dev, out->m, NULL);
		v->p_DestroyBuffer(v->dev, out->b, NULL);
		memset(out, 0, sizeof(*out));
		return 0;
	}
	if (props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) {
		if (v->p_MapMemory(v->dev, out->m, 0, VK_WHOLE_SIZE, 0, &out->map) != VK_SUCCESS) {
			v->p_FreeMemory(v->dev, out->m, NULL);
			v->p_DestroyBuffer(v->dev, out->b, NULL);
			memset(out, 0, sizeof(*out));
			return 0;
		}
	}
	return 1;
}

static void vk_freebuf(vk_ctx_t *v, vk_buf_t *b)
{
	if (b->map)
		v->p_UnmapMemory(v->dev, b->m);
	if (b->b)
		v->p_DestroyBuffer(v->dev, b->b, NULL);
	if (b->m)
		v->p_FreeMemory(v->dev, b->m, NULL);
	memset(b, 0, sizeof(*b));
}

typedef struct {
	VkShaderModule mod;
	VkDescriptorSetLayout dsl;
	VkPipelineLayout pl;
	VkPipeline pipe;
	VkDescriptorPool dp;
	VkDescriptorSet ds;
} vk_pipe_t;

static int vk_mkpipe(vk_ctx_t *v, const void *code, size_t code_bytes, uint32_t pc_bytes, VkBuffer out_buf, vk_pipe_t *p)
{
	memset(p, 0, sizeof(*p));
	VkShaderModuleCreateInfo si = {
		.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.codeSize = code_bytes,
		.pCode = (const uint32_t *)code
	};
	if (v->p_CreateShaderModule(v->dev, &si, NULL, &p->mod) != VK_SUCCESS)
		return 0;
	VkDescriptorSetLayoutBinding b = {
		.binding = 0,
		.descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
		.descriptorCount = 1,
		.stageFlags = VK_SHADER_STAGE_COMPUTE_BIT
	};
	VkDescriptorSetLayoutCreateInfo dl = {
		.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		.bindingCount = 1,
		.pBindings = &b
	};
	if (v->p_CreateDescriptorSetLayout(v->dev, &dl, NULL, &p->dsl) != VK_SUCCESS)
		return 0;
	VkPushConstantRange pc = { .stageFlags = VK_SHADER_STAGE_COMPUTE_BIT, .offset = 0, .size = pc_bytes };
	VkPipelineLayoutCreateInfo pli = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.setLayoutCount = 1,
		.pSetLayouts = &p->dsl,
		.pushConstantRangeCount = pc_bytes ? 1u : 0u,
		.pPushConstantRanges = pc_bytes ? &pc : NULL
	};
	if (v->p_CreatePipelineLayout(v->dev, &pli, NULL, &p->pl) != VK_SUCCESS)
		return 0;
	VkComputePipelineCreateInfo ci = {
		.sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
		.layout = p->pl,
		.stage = {
			.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.stage = VK_SHADER_STAGE_COMPUTE_BIT,
			.module = p->mod,
			.pName = "main"
		}
	};
	if (v->p_CreateComputePipelines(v->dev, VK_NULL_HANDLE, 1, &ci, NULL, &p->pipe) != VK_SUCCESS)
		return 0;
	VkDescriptorPoolSize ps = { .type = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1 };
	VkDescriptorPoolCreateInfo dpi = {
		.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO,
		.maxSets = 1,
		.poolSizeCount = 1,
		.pPoolSizes = &ps
	};
	if (v->p_CreateDescriptorPool(v->dev, &dpi, NULL, &p->dp) != VK_SUCCESS)
		return 0;
	VkDescriptorSetAllocateInfo dai = {
		.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
		.descriptorPool = p->dp,
		.descriptorSetCount = 1,
		.pSetLayouts = &p->dsl
	};
	if (v->p_AllocateDescriptorSets(v->dev, &dai, &p->ds) != VK_SUCCESS)
		return 0;
	VkDescriptorBufferInfo dbi = { .buffer = out_buf, .offset = 0, .range = VK_WHOLE_SIZE };
	VkWriteDescriptorSet w = {
		.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
		.dstSet = p->ds,
		.dstBinding = 0,
		.descriptorCount = 1,
		.descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
		.pBufferInfo = &dbi
	};
	v->p_UpdateDescriptorSets(v->dev, 1, &w, 0, NULL);
	return 1;
}

static void vk_freepipe(vk_ctx_t *v, vk_pipe_t *p)
{
	if (p->dp) v->p_DestroyDescriptorPool(v->dev, p->dp, NULL);
	if (p->pipe) v->p_DestroyPipeline(v->dev, p->pipe, NULL);
	if (p->pl) v->p_DestroyPipelineLayout(v->dev, p->pl, NULL);
	if (p->dsl) v->p_DestroyDescriptorSetLayout(v->dev, p->dsl, NULL);
	if (p->mod) v->p_DestroyShaderModule(v->dev, p->mod, NULL);
	memset(p, 0, sizeof(*p));
}

static int vk_run_cb(vk_ctx_t *v, VkCommandBuffer cb)
{
	VkSubmitInfo sub = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };
	if (v->p_QueueSubmit(v->queue, 1, &sub, v->fence) != VK_SUCCESS)
		return 0;
	if (v->p_WaitForFences(v->dev, 1, &v->fence, VK_TRUE, UINT64_MAX) != VK_SUCCESS)
		return 0;
	if (v->p_ResetFences(v->dev, 1, &v->fence) != VK_SUCCESS)
		return 0;
	return 1;
}

static int vk_alloc_cb(vk_ctx_t *v, VkCommandBuffer *cb)
{
	VkCommandBufferAllocateInfo ai = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.commandPool = v->cpool,
		.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY,
		.commandBufferCount = 1
	};
	return v->p_AllocateCommandBuffers(v->dev, &ai, cb) == VK_SUCCESS;
}

static int str_contains_ci(const char *hay, const char *needle)
{
	size_t nlen = strlen(needle);
	if (nlen == 0)
		return 1;
	for (; *hay; hay++) {
		size_t i = 0;
		while (i < nlen && hay[i] && tolower((unsigned char)hay[i]) == tolower((unsigned char)needle[i]))
			i++;
		if (i == nlen)
			return 1;
	}
	return 0;
}

static int probe_vulkan_gpu(cal_result_t *res, const char *spv_dir, const char *dev_filter,
                            int allow_cpu_vk, int quick)
{
	vk_ctx_t v;
	if (!vk_open_loader(&v))
		return 0;

	VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_0 };
	VkInstanceCreateInfo ii = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
	if (v.p_CreateInstance(&ii, NULL, &v.inst) != VK_SUCCESS)
		return 0;

	VK_LOAD_INST(&v, DestroyInstance);
	VK_LOAD_INST(&v, EnumeratePhysicalDevices);
	VK_LOAD_INST(&v, GetPhysicalDeviceProperties);
	VK_LOAD_INST(&v, GetPhysicalDeviceMemoryProperties);
	VK_LOAD_INST(&v, GetPhysicalDeviceQueueFamilyProperties);
	VK_LOAD_INST(&v, CreateDevice);
	VK_LOAD_INST(&v, GetDeviceProcAddr);

	uint32_t n = 16;
	VkPhysicalDevice pds[16];
	if (v.p_EnumeratePhysicalDevices(v.inst, &n, pds) != VK_SUCCESS || n == 0) {
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}

	int best = -1, best_rank = -1;
	int explicit_idx = -1;
	if (dev_filter && isdigit((unsigned char)dev_filter[0])) {
		char *endp = NULL;
		long idx = strtol(dev_filter, &endp, 10);
		if (endp && *endp == '\0' && idx >= 0 && idx < (long)n)
			explicit_idx = (int)idx;
	}
	for (uint32_t i = 0; i < n; i++) {
		VkPhysicalDeviceProperties props;
		v.p_GetPhysicalDeviceProperties(pds[i], &props);
		if (explicit_idx >= 0) {
			if ((int)i == explicit_idx) {
				best = (int)i;
				break;
			}
			continue;
		}
		if (dev_filter) {
			if (!str_contains_ci(props.deviceName, dev_filter))
				continue;
		} else if (!allow_cpu_vk && props.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU) {
			continue;
		}
		int rank = (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) ? 3 :
		           (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU) ? 2 :
		           (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU) ? 1 : 0;
		if (rank > best_rank) {
			best_rank = rank;
			best = (int)i;
		}
	}
	if (best < 0) {
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}
	v.pd = pds[best];

	VkPhysicalDeviceProperties props;
	v.p_GetPhysicalDeviceProperties(v.pd, &props);
	uint32_t nq = 16;
	VkQueueFamilyProperties qf[16];
	v.p_GetPhysicalDeviceQueueFamilyProperties(v.pd, &nq, qf);
	v.family = UINT32_MAX;
	int have_ts = 0;
	for (uint32_t i = 0; i < nq; i++) {
		if ((qf[i].queueFlags & VK_QUEUE_COMPUTE_BIT) && qf[i].timestampValidBits) {
			v.family = i;
			have_ts = 1;
			break;
		}
	}
	if (v.family == UINT32_MAX) {
		for (uint32_t i = 0; i < nq; i++) {
			if (qf[i].queueFlags & VK_QUEUE_COMPUTE_BIT) {
				v.family = i;
				break;
			}
		}
	}
	if (v.family == UINT32_MAX) {
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}

	float prio = 1.0f;
	VkDeviceQueueCreateInfo qi = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queueFamilyIndex = v.family,
		.queueCount = 1,
		.pQueuePriorities = &prio
	};
	VkDeviceCreateInfo di = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.queueCreateInfoCount = 1,
		.pQueueCreateInfos = &qi
	};
	if (v.p_CreateDevice(v.pd, &di, NULL, &v.dev) != VK_SUCCESS) {
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}

	VK_LOAD_DEV(&v, DestroyDevice);
	VK_LOAD_DEV(&v, GetDeviceQueue);
	VK_LOAD_DEV(&v, CreateCommandPool);
	VK_LOAD_DEV(&v, DestroyCommandPool);
	VK_LOAD_DEV(&v, AllocateCommandBuffers);
	VK_LOAD_DEV(&v, BeginCommandBuffer);
	VK_LOAD_DEV(&v, EndCommandBuffer);
	VK_LOAD_DEV(&v, CreateFence);
	VK_LOAD_DEV(&v, DestroyFence);
	VK_LOAD_DEV(&v, WaitForFences);
	VK_LOAD_DEV(&v, ResetFences);
	VK_LOAD_DEV(&v, QueueSubmit);
	VK_LOAD_DEV(&v, DeviceWaitIdle);
	VK_LOAD_DEV(&v, CreateBuffer);
	VK_LOAD_DEV(&v, DestroyBuffer);
	VK_LOAD_DEV(&v, GetBufferMemoryRequirements);
	VK_LOAD_DEV(&v, AllocateMemory);
	VK_LOAD_DEV(&v, FreeMemory);
	VK_LOAD_DEV(&v, BindBufferMemory);
	VK_LOAD_DEV(&v, MapMemory);
	VK_LOAD_DEV(&v, UnmapMemory);
	VK_LOAD_DEV(&v, CreateShaderModule);
	VK_LOAD_DEV(&v, DestroyShaderModule);
	VK_LOAD_DEV(&v, CreateDescriptorSetLayout);
	VK_LOAD_DEV(&v, DestroyDescriptorSetLayout);
	VK_LOAD_DEV(&v, CreatePipelineLayout);
	VK_LOAD_DEV(&v, DestroyPipelineLayout);
	VK_LOAD_DEV(&v, CreateComputePipelines);
	VK_LOAD_DEV(&v, DestroyPipeline);
	VK_LOAD_DEV(&v, CreateDescriptorPool);
	VK_LOAD_DEV(&v, DestroyDescriptorPool);
	VK_LOAD_DEV(&v, AllocateDescriptorSets);
	VK_LOAD_DEV(&v, UpdateDescriptorSets);
	VK_LOAD_DEV(&v, CreateQueryPool);
	VK_LOAD_DEV(&v, DestroyQueryPool);
	VK_LOAD_DEV(&v, GetQueryPoolResults);
	VK_LOAD_DEV(&v, CmdResetQueryPool);
	VK_LOAD_DEV(&v, CmdWriteTimestamp);
	VK_LOAD_DEV(&v, CmdBindPipeline);
	VK_LOAD_DEV(&v, CmdBindDescriptorSets);
	VK_LOAD_DEV(&v, CmdPushConstants);
	VK_LOAD_DEV(&v, CmdDispatch);
	VK_LOAD_DEV(&v, CmdCopyBuffer);
	VK_LOAD_DEV(&v, CmdPipelineBarrier);

	v.p_GetDeviceQueue(v.dev, v.family, 0, &v.queue);
	VkCommandPoolCreateInfo cpi = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.queueFamilyIndex = v.family,
		.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT
	};
	VkFenceCreateInfo fi = { .sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
	if (v.p_CreateCommandPool(v.dev, &cpi, NULL, &v.cpool) != VK_SUCCESS ||
	    v.p_CreateFence(v.dev, &fi, NULL, &v.fence) != VK_SUCCESS) {
		v.p_DestroyDevice(v.dev, NULL);
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}

	/* Detect UMA vs discrete topology */
	res->gpu_is_uma = (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU ||
	                   props.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU) ? 1 : 0;
	snprintf(res->gpu_name, sizeof(res->gpu_name), "%s", props.deviceName);
	res->gpu_vendor_id = props.vendorID;
	res->gpu_device_id = props.deviceID;
	res->gpu_ts_period_ns = (double)props.limits.timestampPeriod;
	res->gpu_warp_width = 32;

	/* Load or build SPIR-V modules */
	size_t empty_n = 0, fadd_n = 0;
	void *empty_code = NULL, *fadd_code = NULL;
	if (spv_dir) {
		char p1[1024], p2[1024];
		snprintf(p1, sizeof(p1), "%s/empty.spv", spv_dir);
		snprintf(p2, sizeof(p2), "%s/fadd.spv", spv_dir);
		empty_code = slurp_file(p1, &empty_n);
		fadd_code = slurp_file(p2, &fadd_n);
	}
	if (!empty_code)
		empty_code = build_empty_spv(&empty_n);
	if (!fadd_code)
		fadd_code = build_fadd_spv(&fadd_n);

	const uint32_t groups = quick ? 2048u : 8192u;
	const uint32_t lanes = groups * 64u;
	const uint32_t iter = quick ? 2048u : 8192u;

	vk_buf_t out_buf;
	vk_pipe_t p_empty, p_fadd;
	memset(&out_buf, 0, sizeof(out_buf));
	memset(&p_empty, 0, sizeof(p_empty));
	memset(&p_fadd, 0, sizeof(p_fadd));
	int ok = vk_mkbuf(&v, (VkDeviceSize)lanes * 4u, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT,
	                  VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, &out_buf) &&
	         vk_mkpipe(&v, empty_code, empty_n, 0, out_buf.b, &p_empty) &&
	         vk_mkpipe(&v, fadd_code, fadd_n, 12, out_buf.b, &p_fadd);
	free(empty_code);
	free(fadd_code);
	if (!ok) {
		vk_freepipe(&v, &p_fadd);
		vk_freepipe(&v, &p_empty);
		vk_freebuf(&v, &out_buf);
		v.p_DestroyFence(v.dev, v.fence, NULL);
		v.p_DestroyCommandPool(v.dev, v.cpool, NULL);
		v.p_DestroyDevice(v.dev, NULL);
		v.p_DestroyInstance(v.inst, NULL);
		return 0;
	}

	VkQueryPool qp = VK_NULL_HANDLE;
	if (have_ts && props.limits.timestampPeriod > 0.0f) {
		VkQueryPoolCreateInfo qpi = {
			.sType = VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
			.queryType = VK_QUERY_TYPE_TIMESTAMP,
			.queryCount = 2
		};
		if (v.p_CreateQueryPool(v.dev, &qpi, NULL, &qp) != VK_SUCCESS)
			qp = VK_NULL_HANDLE;
	}

	VkCommandBufferBeginInfo bi = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
	int probe_ok = 1;

	/* 1. D: empty dispatch submit-to-fence round-trip */
	{
		VkCommandBuffer cb_empty = VK_NULL_HANDLE;
		int n_disp = quick ? 200 : 1000;
		int n_warm = quick ? 20 : 80;
		double *samples = NULL;
		if (!vk_alloc_cb(&v, &cb_empty)) {
			probe_ok = 0;
			goto vk_cleanup;
		}
		samples = (double *)malloc((size_t)n_disp * sizeof(double));
		if (!samples) {
			probe_ok = 0;
			goto vk_cleanup;
		}
		v.p_BeginCommandBuffer(cb_empty, &bi);
		v.p_CmdBindPipeline(cb_empty, VK_PIPELINE_BIND_POINT_COMPUTE, p_empty.pipe);
		v.p_CmdBindDescriptorSets(cb_empty, VK_PIPELINE_BIND_POINT_COMPUTE, p_empty.pl, 0, 1, &p_empty.ds, 0, NULL);
		v.p_CmdDispatch(cb_empty, 1, 1, 1);
		v.p_EndCommandBuffer(cb_empty);

		for (int i = 0; i < n_warm; i++)
			vk_run_cb(&v, cb_empty);
		for (int i = 0; i < n_disp; i++) {
			double t0 = now_sec();
			vk_run_cb(&v, cb_empty);
			samples[i] = (now_sec() - t0) * 1e6;
		}
		res->gpu_dispatch_us = percentile(samples, (size_t)n_disp, 0.50);
		res->gpu_dispatch_p10_us = percentile(samples, (size_t)n_disp, 0.10);
		res->gpu_dispatch_p90_us = percentile(samples, (size_t)n_disp, 0.90);
		free(samples);
	}

	/* 2. B: compute->compute pipeline barrier incremental cost (64 dispatches + 63 barriers) */
	{
		enum { B_STEPS = 64 };
		VkCommandBuffer cb_bar = VK_NULL_HANDLE;
		if (!vk_alloc_cb(&v, &cb_bar)) {
			probe_ok = 0;
			goto vk_cleanup;
		}
		v.p_BeginCommandBuffer(cb_bar, &bi);
		if (qp)
			v.p_CmdResetQueryPool(cb_bar, qp, 0, 2);
		v.p_CmdBindPipeline(cb_bar, VK_PIPELINE_BIND_POINT_COMPUTE, p_empty.pipe);
		v.p_CmdBindDescriptorSets(cb_bar, VK_PIPELINE_BIND_POINT_COMPUTE, p_empty.pl, 0, 1, &p_empty.ds, 0, NULL);
		if (qp)
			v.p_CmdWriteTimestamp(cb_bar, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, qp, 0);
		VkMemoryBarrier mb = {
			.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER,
			.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT,
			.dstAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_SHADER_WRITE_BIT
		};
		for (int i = 0; i < B_STEPS; i++) {
			v.p_CmdDispatch(cb_bar, 1, 1, 1);
			if (i + 1 < B_STEPS)
				v.p_CmdPipelineBarrier(cb_bar, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
				                       VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0, 1, &mb, 0, NULL, 0, NULL);
		}
		if (qp)
			v.p_CmdWriteTimestamp(cb_bar, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, qp, 1);
		v.p_EndCommandBuffer(cb_bar);

		double b_runs[21];
		int b_n = quick ? 9 : 21;
		for (int i = 0; i < 4; i++)
			vk_run_cb(&v, cb_bar);
		for (int i = 0; i < b_n; i++) {
			double t0 = now_sec();
			vk_run_cb(&v, cb_bar);
			double host_us = (now_sec() - t0) * 1e6;
			if (qp) {
				uint64_t ts[2] = { 0, 0 };
				if (v.p_GetQueryPoolResults(v.dev, qp, 0, 2, sizeof(ts), ts, sizeof(uint64_t),
				                            VK_QUERY_RESULT_64_BIT | VK_QUERY_RESULT_WAIT_BIT) == VK_SUCCESS &&
				    ts[1] > ts[0]) {
					double gpu_us = (double)(ts[1] - ts[0]) * (double)props.limits.timestampPeriod * 1e-3;
					b_runs[i] = gpu_us / (double)(B_STEPS - 1);
					continue;
				}
			}
			double delta = host_us - res->gpu_dispatch_us;
			b_runs[i] = (delta > 0.0) ? (delta / (double)(B_STEPS - 1)) : 0.2;
		}
		res->gpu_barrier_us = percentile(b_runs, (size_t)b_n, 0.50);
		if (res->gpu_barrier_us < 0.05)
			res->gpu_barrier_us = 0.05;
	}

	/* 3. F_gpu: saturated compute FP32 FADD throughput */
	{
		VkCommandBuffer cb_fadd = VK_NULL_HANDLE;
		if (!vk_alloc_cb(&v, &cb_fadd)) {
			probe_ok = 0;
			goto vk_cleanup;
		}
		struct { float a, b; uint32_t iter; } pcv = { 1e-7f, 2e-7f, iter };
		v.p_BeginCommandBuffer(cb_fadd, &bi);
		if (qp)
			v.p_CmdResetQueryPool(cb_fadd, qp, 0, 2);
		v.p_CmdBindPipeline(cb_fadd, VK_PIPELINE_BIND_POINT_COMPUTE, p_fadd.pipe);
		v.p_CmdBindDescriptorSets(cb_fadd, VK_PIPELINE_BIND_POINT_COMPUTE, p_fadd.pl, 0, 1, &p_fadd.ds, 0, NULL);
		v.p_CmdPushConstants(cb_fadd, p_fadd.pl, VK_SHADER_STAGE_COMPUTE_BIT, 0, sizeof(pcv), &pcv);
		if (qp)
			v.p_CmdWriteTimestamp(cb_fadd, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, qp, 0);
		v.p_CmdDispatch(cb_fadd, groups, 1, 1);
		if (qp)
			v.p_CmdWriteTimestamp(cb_fadd, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, qp, 1);
		v.p_EndCommandBuffer(cb_fadd);

		double f_runs[15];
		int f_n = quick ? 7 : 15;
		for (int i = 0; i < 3; i++)
			vk_run_cb(&v, cb_fadd);
		for (int i = 0; i < f_n; i++) {
			double t0 = now_sec();
			vk_run_cb(&v, cb_fadd);
			double host_s = now_sec() - t0;
			if (qp) {
				uint64_t ts[2] = { 0, 0 };
				if (v.p_GetQueryPoolResults(v.dev, qp, 0, 2, sizeof(ts), ts, sizeof(uint64_t),
				                            VK_QUERY_RESULT_64_BIT | VK_QUERY_RESULT_WAIT_BIT) == VK_SUCCESS &&
				    ts[1] > ts[0]) {
					f_runs[i] = (double)(ts[1] - ts[0]) * (double)props.limits.timestampPeriod * 1e-9;
					continue;
				}
			}
			f_runs[i] = host_s;
		}
		double tf = percentile(f_runs, (size_t)f_n, 0.50);
		double total_lane_fadds = (double)lanes * 8.0 * (double)iter;
		res->gpu_gflops = (tf > 0.0) ? (total_lane_fadds / tf / 1e9) : 100.0;
		res->gpu_warp_fadds_per_s = (tf > 0.0) ? ((total_lane_fadds / (double)res->gpu_warp_width) / tf) : 1e9;
	}

	/* 4. Asymmetric Host <-> Device transfer sweep (4 KiB .. 4 MiB) */
	{
		VkDeviceSize max_sz = (VkDeviceSize)SWEEP_KIB[PLACECAL_SWEEP_N - 1] * 1024u;
		vk_buf_t b_up, b_rb, b_dev;
		memset(&b_up, 0, sizeof(b_up));
		memset(&b_rb, 0, sizeof(b_rb));
		memset(&b_dev, 0, sizeof(b_dev));
		unsigned char *cpu_mem = (unsigned char *)malloc((size_t)max_sz);
		int up_ok = cpu_mem != NULL &&
		            vk_mkbuf(&v, max_sz, VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
		                     VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, &b_up);
		/* Prefer HOST_CACHED for D2H readback staging (avoids uncached WC read penalty), fallback to coherent */
		int rb_ok = up_ok &&
		            (vk_mkbuf(&v, max_sz, VK_BUFFER_USAGE_TRANSFER_DST_BIT,
		                      VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT |
		                      VK_MEMORY_PROPERTY_HOST_CACHED_BIT, &b_rb) ||
		             vk_mkbuf(&v, max_sz, VK_BUFFER_USAGE_TRANSFER_DST_BIT,
		                      VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, &b_rb));
		int xok = rb_ok &&
		          vk_mkbuf(&v, max_sz, VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT,
		                   VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, &b_dev);
		if (xok) {
			memset(cpu_mem, 0x5a, (size_t)max_sz);
			int reps = quick ? 15 : 41;
			double *ts = (double *)malloc((size_t)reps * sizeof(double));
			if (!ts) {
				probe_ok = 0;
			}
			for (int s = 0; ts && s < PLACECAL_SWEEP_N; s++) {
				VkDeviceSize sz = (VkDeviceSize)SWEEP_KIB[s] * 1024u;
				VkBufferCopy cp = { .size = sz };
				VkMemoryBarrier mb = {
					.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER,
					.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT,
					.dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT
				};
				VkCommandBuffer cb_h2d = VK_NULL_HANDLE;
				VkCommandBuffer cb_d2h = VK_NULL_HANDLE;
				VkCommandBuffer cb_rt = VK_NULL_HANDLE;
				if (!vk_alloc_cb(&v, &cb_h2d) ||
				    !vk_alloc_cb(&v, &cb_d2h) ||
				    !vk_alloc_cb(&v, &cb_rt)) {
					probe_ok = 0;
					break;
				}
				v.p_BeginCommandBuffer(cb_h2d, &bi);
				v.p_CmdCopyBuffer(cb_h2d, b_up.b, b_dev.b, 1, &cp);
				v.p_EndCommandBuffer(cb_h2d);

				v.p_BeginCommandBuffer(cb_d2h, &bi);
				v.p_CmdCopyBuffer(cb_d2h, b_dev.b, b_rb.b, 1, &cp);
				v.p_EndCommandBuffer(cb_d2h);

				v.p_BeginCommandBuffer(cb_rt, &bi);
				v.p_CmdCopyBuffer(cb_rt, b_up.b, b_dev.b, 1, &cp);
				v.p_CmdPipelineBarrier(cb_rt, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT,
				                       0, 1, &mb, 0, NULL, 0, NULL);
				v.p_CmdCopyBuffer(cb_rt, b_dev.b, b_rb.b, 1, &cp);
				v.p_EndCommandBuffer(cb_rt);

				/* H2D */
				for (int i = 0; i < 4; i++) {
					memcpy(b_up.map, cpu_mem, (size_t)sz);
					vk_run_cb(&v, cb_h2d);
				}
				for (int i = 0; i < reps; i++) {
					double t0 = now_sec();
					memcpy(b_up.map, cpu_mem, (size_t)sz);
					vk_run_cb(&v, cb_h2d);
					ts[i] = (now_sec() - t0) * 1e6;
				}
				res->xfer[s].kib = SWEEP_KIB[s];
				res->xfer[s].h2d_us = percentile(ts, (size_t)reps, 0.25);

				/* D2H */
				for (int i = 0; i < 4; i++) {
					vk_run_cb(&v, cb_d2h);
					memcpy(cpu_mem, b_rb.map, (size_t)sz);
				}
				for (int i = 0; i < reps; i++) {
					double t0 = now_sec();
					vk_run_cb(&v, cb_d2h);
					memcpy(cpu_mem, b_rb.map, (size_t)sz);
					ts[i] = (now_sec() - t0) * 1e6;
				}
				res->xfer[s].d2h_us = percentile(ts, (size_t)reps, 0.25);

				/* RT (host -> dev -> host) */
				for (int i = 0; i < 4; i++) {
					memcpy(b_up.map, cpu_mem, (size_t)sz);
					vk_run_cb(&v, cb_rt);
					memcpy(cpu_mem, b_rb.map, (size_t)sz);
				}
				for (int i = 0; i < reps; i++) {
					double t0 = now_sec();
					memcpy(b_up.map, cpu_mem, (size_t)sz);
					vk_run_cb(&v, cb_rt);
					memcpy(cpu_mem, b_rb.map, (size_t)sz);
					ts[i] = (now_sec() - t0) * 1e6;
				}
				res->xfer[s].rt_us = percentile(ts, (size_t)reps, 0.25);
			}
			free(ts);
		}
		free(cpu_mem);
		vk_freebuf(&v, &b_dev);
		vk_freebuf(&v, &b_rb);
		vk_freebuf(&v, &b_up);
	}

vk_cleanup:
	v.p_DeviceWaitIdle(v.dev);
	if (qp) v.p_DestroyQueryPool(v.dev, qp, NULL);
	vk_freepipe(&v, &p_fadd);
	vk_freepipe(&v, &p_empty);
	vk_freebuf(&v, &out_buf);
	v.p_DestroyFence(v.dev, v.fence, NULL);
	v.p_DestroyCommandPool(v.dev, v.cpool, NULL);
	v.p_DestroyDevice(v.dev, NULL);
	v.p_DestroyInstance(v.inst, NULL);
	if (!probe_ok)
		return 0;
	res->gpu_present = 1;
	return 1;
}

#else
static int probe_vulkan_gpu(cal_result_t *res, const char *spv_dir, const char *dev_filter,
                            int allow_cpu_vk, int quick)
{
	(void)res; (void)spv_dir; (void)dev_filter; (void)allow_cpu_vk; (void)quick;
	return 0;
}
#endif

/* ---- derived passplan, bufplan, and crossover calculations --------------------------------- */

static uint64_t clamp_u64(double v, uint64_t lo)
{
	if (!(v >= (double)lo))
		return lo;
	return (uint64_t)(v + 0.5);
}

static void derive_costs(cal_result_t *r)
{
	/* DRAM bandwidth from largest memcpy sweep point (16 MiB) */
	r->cpu_dram_gb_s = r->mem[PLACECAL_MEM_N - 1].gb_s;
	r->cpu_dram_ns_per_kib = r->mem[PLACECAL_MEM_N - 1].ns_per_kib;

	/* CPU scalar throughput from fp-fma / fp-add */
	double fp_rtp_ns = r->ops[3].rtp_ns; /* fp-add */
	r->cpu_scalar_gflops = (fp_rtp_ns > 0.0) ? (1.0 / fp_rtp_ns) : 5.0;

	/* 1 work-item = 64 FP32 ops; picoseconds (ps) gives sub-ns precision for high-TFLOPS GPUs */
	r->pp_cpu_item_ps = clamp_u64(64.0 * fp_rtp_ns * 1000.0, 100);
	r->pp_cpu_simd_item_ps = clamp_u64((64.0 / r->cpu_simd_gflops) * 1000.0, 50);
	/* bufplan: femtoseconds per byte = 1e6 / GB_s */
	r->bp_cpu_copy_fs_b = clamp_u64(1e6 / (r->cpu_dram_gb_s > 0.01 ? r->cpu_dram_gb_s : 10.0), 1000);

	if (r->gpu_present) {
		fit_transfer(r->xfer, 0, &r->h2d_fit);
		fit_transfer(r->xfer, 1, &r->d2h_fit);
		r->win256_rt_us = r->xfer[3].rt_us; /* index 3 = 256 KiB */

		double f_cpu_hz = r->cpu_ghz * 1e9;
		double k = f_cpu_hz / (r->gpu_warp_fadds_per_s > 1.0 ? r->gpu_warp_fadds_per_s : 1e9);
		r->place_k_ppm = clamp_u64(k * 1e6, 1);
		r->place_dispatch_units = clamp_u64((r->gpu_dispatch_us * 1e-6) * f_cpu_hz * 1000.0, 1);
		r->place_window_units = clamp_u64((r->win256_rt_us * 1e-6) * f_cpu_hz * 1000.0, 1);

		r->pp_gpu_launch_ps = clamp_u64(r->gpu_dispatch_us * 1e6, 1000);
		r->pp_gpu_item_ps = clamp_u64((64.0 / (r->gpu_gflops > 0.1 ? r->gpu_gflops : 1.0)) * 1000.0, 1);
		r->pp_gpu_barrier_ps = clamp_u64(r->gpu_barrier_us * 1e6, 100);
		r->pp_h2d_launch_ps = clamp_u64(r->h2d_fit.launch_us * 1e6, 1000);
		r->pp_h2d_per_kib_ps = clamp_u64(r->h2d_fit.per_kib_us * 1e6, 100);
		r->pp_d2h_launch_ps = clamp_u64(r->d2h_fit.launch_us * 1e6, 1000);
		r->pp_d2h_per_kib_ps = clamp_u64(r->d2h_fit.per_kib_us * 1e6, 100);

		r->bp_h2d_fs_b = clamp_u64(1e6 / (r->h2d_fit.gb_s > 0.01 ? r->h2d_fit.gb_s : 1.0), 1000);
		r->bp_d2h_fs_b = clamp_u64(1e6 / (r->d2h_fit.gb_s > 0.01 ? r->d2h_fit.gb_s : 1.0), 1000);
		r->bp_dispatch_fs = clamp_u64(r->gpu_dispatch_us * 1e9, 1000000);

		/* Exact GPU-vs-CPU crossover item counts (64-op items):
		 *   cpu_ps(N) = N * pp_cpu_item_ps
		 *   gpu_ps(N, kib) = pp_gpu_launch_ps + (kib > 0 ? h2d + d2h : 0) + N * pp_gpu_item_ps
		 *   N* = ceil(overhead_ps / (pp_cpu_item_ps - pp_gpu_item_ps))
		 */
		for (int i = 0; i < PLACECAL_CROSS_N; i++) {
			uint32_t kib = CROSS_KIB[i];
			uint64_t ovh_ps = r->pp_gpu_launch_ps;
			if (kib > 0) {
				ovh_ps += r->pp_h2d_launch_ps + (uint64_t)kib * r->pp_h2d_per_kib_ps;
				ovh_ps += r->pp_d2h_launch_ps + (uint64_t)kib * r->pp_d2h_per_kib_ps;
			}
			r->cross[i].kib = kib;
			r->cross[i].total_ovh_us = (double)ovh_ps * 1e-6;
			if (r->pp_cpu_item_ps > r->pp_gpu_item_ps) {
				uint64_t diff = r->pp_cpu_item_ps - r->pp_gpu_item_ps;
				r->cross[i].items_64op = (ovh_ps + diff - 1u) / diff;
			} else {
				r->cross[i].items_64op = 0; /* CPU always faster */
			}
		}
	}
}

/* ---- deterministic reference profile (--mock for zero-flakiness CI) ------------------------ */

static void fill_mock_profile(cal_result_t *r)
{
	memset(r, 0, sizeof(*r));
	r->is_mock = 1;
	snprintf(r->host_slug, sizeof(r->host_slug), "mock-silicon");
	snprintf(r->cpu_isa, sizeof(r->cpu_isa), "x86");
	r->cpu_ghz = 5.0;

	const struct { const char *n; double lat; double rtp; } mops[7] = {
		{ "alu",       1.00, 0.25 },
		{ "imul",      3.00, 1.00 },
		{ "idiv",     14.00, 5.00 },
		{ "fp-add",    3.00, 0.50 },
		{ "fp-mul",    3.00, 0.50 },
		{ "fp-fma",    4.00, 0.50 },
		{ "simd-fadd", 1.00, 0.25 },
	};
	for (int i = 0; i < 7; i++) {
		r->ops[i].name = mops[i].n;
		r->ops[i].lat_cyc = mops[i].lat;
		r->ops[i].rtp_cyc = mops[i].rtp;
		r->ops[i].lat_ns = mops[i].lat / r->cpu_ghz;
		r->ops[i].rtp_ns = mops[i].rtp / r->cpu_ghz;
	}
	r->cpu_simd_gflops = 80.0;

	const double mgb[PLACECAL_MEM_N] = { 120.0, 90.0, 50.0, 32.0 };
	for (int i = 0; i < PLACECAL_MEM_N; i++) {
		r->mem[i].kib = MEM_KIB[i];
		r->mem[i].gb_s = mgb[i];
		r->mem[i].ns_per_kib = 1024.0 / mgb[i];
	}

	r->gpu_present = 1;
	r->gpu_is_uma = 0;
	snprintf(r->gpu_name, sizeof(r->gpu_name), "Mock Discrete Compute GPU");
	r->gpu_vendor_id = 0x1002;
	r->gpu_device_id = 0x73df;
	r->gpu_ts_period_ns = 10.0;
	r->gpu_warp_width = 32;
	r->gpu_dispatch_us = 45.0;
	r->gpu_dispatch_p10_us = 42.0;
	r->gpu_dispatch_p90_us = 50.0;
	r->gpu_barrier_us = 1.2;
	r->gpu_warp_fadds_per_s = 2.0e11;
	r->gpu_gflops = 6400.0;

	/* Synthetic linear H2D (20 us + 0.08 us/KiB = 12.8 GB/s) & D2H (25 us + 0.10 us/KiB = 10.24 GB/s) */
	for (int i = 0; i < PLACECAL_SWEEP_N; i++) {
		double k = (double)SWEEP_KIB[i];
		r->xfer[i].kib = SWEEP_KIB[i];
		r->xfer[i].h2d_us = 20.0 + 0.08 * k;
		r->xfer[i].d2h_us = 25.0 + 0.10 * k;
		r->xfer[i].rt_us = 45.0 + 0.18 * k;
	}
	derive_costs(r);
}

/* ---- emitters: text, canonical declarative Lisp, and JSON ---------------------------------- */

static void emit_text(FILE *out, const cal_result_t *r)
{
	fprintf(out, "=== xspe host-silicon calibration (%s%s) ===\n",
	        r->host_slug, r->is_mock ? ", mock" : "");
	fprintf(out, "CPU: isa=%s boost=%.3f GHz scalar=%.2f GFLOPS simd=%.2f GFLOPS dram=%.2f GB/s\n",
	        r->cpu_isa, r->cpu_ghz, r->cpu_scalar_gflops, r->cpu_simd_gflops, r->cpu_dram_gb_s);
	fprintf(out, "CPU micro-ops:\n");
	for (int i = 0; i < 7; i++) {
		fprintf(out, "  %-10s lat=%6.2f cyc (%5.2f ns)  rtp=%5.2f cyc (%5.2f ns)\n",
		        r->ops[i].name, r->ops[i].lat_cyc, r->ops[i].lat_ns, r->ops[i].rtp_cyc, r->ops[i].rtp_ns);
	}
	fprintf(out, "CPU memcpy bandwidth:\n");
	for (int i = 0; i < PLACECAL_MEM_N; i++)
		fprintf(out, "  %6u KiB: %6.2f GB/s (%5.1f ns/KiB)\n",
		        r->mem[i].kib, r->mem[i].gb_s, r->mem[i].ns_per_kib);

	if (!r->gpu_present) {
		fprintf(out, "GPU: none (CPU-only calibration)\n");
		return;
	}
	fprintf(out, "GPU: %s (0x%04x:0x%04x, %s, ts=%.3f ns)\n",
	        r->gpu_name, r->gpu_vendor_id, r->gpu_device_id,
	        r->gpu_is_uma ? "uma" : "discrete", r->gpu_ts_period_ns);
	fprintf(out, "  dispatch D:   median %.2f us (p10 %.2f, p90 %.2f)\n",
	        r->gpu_dispatch_us, r->gpu_dispatch_p10_us, r->gpu_dispatch_p90_us);
	fprintf(out, "  barrier  B:   median %.3f us\n", r->gpu_barrier_us);
	fprintf(out, "  compute F:    %.2f GFLOPS (%.3e warp-fadds/s, W=%u)\n",
	        r->gpu_gflops, r->gpu_warp_fadds_per_s, r->gpu_warp_width);
	fprintf(out, "  transfer H2D: launch %.2f us + %.4f us/KiB (%.2f GB/s)\n",
	        r->h2d_fit.launch_us, r->h2d_fit.per_kib_us, r->h2d_fit.gb_s);
	fprintf(out, "  transfer D2H: launch %.2f us + %.4f us/KiB (%.2f GB/s)\n",
	        r->d2h_fit.launch_us, r->d2h_fit.per_kib_us, r->d2h_fit.gb_s);
	fprintf(out, "  sweep (KiB -> H2D / D2H / RT us):\n");
	for (int i = 0; i < PLACECAL_SWEEP_N; i++)
		fprintf(out, "    %4u KiB: %7.2f / %7.2f / %7.2f us\n",
		        r->xfer[i].kib, r->xfer[i].h2d_us, r->xfer[i].d2h_us, r->xfer[i].rt_us);

	fprintf(out, "CPU-vs-GPU crossover (64-FLOP work-items; CPU=%llu ps/item, GPU=%llu ps/item):\n",
	        (unsigned long long)r->pp_cpu_item_ps, (unsigned long long)r->pp_gpu_item_ps);
	for (int i = 0; i < PLACECAL_CROSS_N; i++) {
		fprintf(out, "  payload %4u KiB (overhead %7.2f us): GPU wins at >= %llu items\n",
		        r->cross[i].kib, r->cross[i].total_ovh_us, (unsigned long long)r->cross[i].items_64op);
	}
	fprintf(out, "Legacy place.lisp: +place-k-ppm+ %llu, +place-dispatch-units+ %llu, +place-window-units+ %llu\n",
	        (unsigned long long)r->place_k_ppm,
	        (unsigned long long)r->place_dispatch_units,
	        (unsigned long long)r->place_window_units);
}

static void emit_lisp(FILE *out, const cal_result_t *r)
{
	fprintf(out, ";;;; Auto-calibrated host silicon cost overlay (%s%s).\n",
	        r->host_slug, r->is_mock ? ", mock" : "");
	fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n");
	fprintf(out, ";;;; Generated by tools/placecal (schema %s); never hand-edit measured numbers.\n",
	        PLACECAL_SCHEMA);
	if (r->gpu_present) {
		fprintf(out, ";;;; Legacy place.lisp constants: +place-k-ppm+ %llu, +place-dispatch-units+ %llu, +place-window-units+ %llu\n",
		        (unsigned long long)r->place_k_ppm,
		        (unsigned long long)r->place_dispatch_units,
		        (unsigned long long)r->place_window_units);
	}
	fprintf(out, "\n(in-package :core)\n\n");

	/* 1. Declarative CPU micro-op cost model (src/core/cost.lisp) */
	fprintf(out, "(defcostmodel %s-cpu\n", r->host_slug);
	fprintf(out, "  :isa :%s :role :cpu :unit :cycle\n", r->cpu_isa);
	fprintf(out, "  :doc \"Live-calibrated CPU cost model (%.3f GHz, dram %.2f GB/s)\"\n",
	        r->cpu_ghz, r->cpu_dram_gb_s);
	fprintf(out, "  :props (:clock-mhz %llu :dram-mbps %llu :scalar-gflops %llu :simd-gflops %llu)\n",
	        (unsigned long long)clamp_u64(r->cpu_ghz * 1000.0, 1),
	        (unsigned long long)clamp_u64(r->cpu_dram_gb_s * 1000.0, 1),
	        (unsigned long long)clamp_u64(r->cpu_scalar_gflops, 1),
	        (unsigned long long)clamp_u64(r->cpu_simd_gflops, 1));
	fprintf(out, "  :rows (\n");
	for (int i = 0; i < 7; i++) {
		fprintf(out, "         (:%-9s (:x %.2f %.2f nil \"\" :m))\n",
		        r->ops[i].name, r->ops[i].lat_cyc, r->ops[i].rtp_cyc);
	}
	fprintf(out, "         (:mem-copy  (:x nil %.2f nil \"\" :m))))\n\n",
	        r->cpu_dram_ns_per_kib * r->cpu_ghz);

	/* 2. Declarative multi-silicon placement host (src/core/passplan.lisp)
	 *    Unit: picoseconds (ps) per 64-op work-item / transfer / barrier. */
	fprintf(out, "(define-pass-host :%s\n", r->host_slug);
	fprintf(out, "  :architecture %s\n", r->gpu_present ? ":heterogeneous" : ":cpu");
	fprintf(out, "  :engines ((:cpu :memory :host :pass-capable nil\n");
	fprintf(out, "                  :ops (:draw :clear :clear-masked :dispatch :copy :fill :resolve :write-back :flip :shade-vp :shade-fp)\n");
	fprintf(out, "                  :launch-cost 0 :base-cost 1000 :per-item-cost %llu\n",
	        (unsigned long long)r->pp_cpu_item_ps);
	fprintf(out, "                  :op-item-cost ((:copy . %llu) (:fill . %llu) (:dispatch . %llu) (:shade-vp . %llu) (:shade-fp . %llu) (:flip . 0))\n",
	        (unsigned long long)clamp_u64(r->cpu_dram_ns_per_kib * 1000.0, 10),
	        (unsigned long long)clamp_u64(r->cpu_dram_ns_per_kib * 1000.0, 10),
	        (unsigned long long)r->pp_cpu_item_ps,
	        (unsigned long long)r->pp_cpu_item_ps,
	        (unsigned long long)(r->pp_cpu_item_ps * 2u));
	fprintf(out, "                  :switch-cost 0%s)",
	        r->gpu_present ? " :async-with (:gpu)" : "");
	if (r->gpu_present) {
		const char *gmem = r->gpu_is_uma ? ":host" : ":device";
		fprintf(out, "\n            (:gpu :memory %s :pass-capable t\n", gmem);
		fprintf(out, "                  :ops (:draw :draw-indirect :clear :clear-masked :dispatch :dispatch-indirect :copy :fill :resolve :write-back :flip :shade-vp :shade-fp)\n");
		fprintf(out, "                  :launch-cost %llu :base-cost 2000 :per-item-cost %llu\n",
		        (unsigned long long)r->pp_gpu_launch_ps,
		        (unsigned long long)r->pp_gpu_item_ps);
		fprintf(out, "                  :op-item-cost ((:dispatch . %llu) (:shade-vp . %llu) (:shade-fp . %llu) (:flip . 0))\n",
		        (unsigned long long)r->pp_gpu_item_ps,
		        (unsigned long long)r->pp_gpu_item_ps,
		        (unsigned long long)r->pp_gpu_item_ps);
		fprintf(out, "                  :switch-cost 10000 :async-with (:cpu)))\n");
		if (!r->gpu_is_uma) {
			fprintf(out, "  :transfers ((:host :device :launch %llu :per-kib %llu :domains (:host :copy))\n",
			        (unsigned long long)r->pp_h2d_launch_ps,
			        (unsigned long long)r->pp_h2d_per_kib_ps);
			fprintf(out, "              (:device :host :launch %llu :per-kib %llu :domains (:host :copy)))\n",
			        (unsigned long long)r->pp_d2h_launch_ps,
			        (unsigned long long)r->pp_d2h_per_kib_ps);
		}
		fprintf(out, "  :barriers ((:cal-compute :cost %llu :domains (:shader :copy))\n",
		        (unsigned long long)r->pp_gpu_barrier_ps);
		fprintf(out, "             (:cal-host    :cost %llu :domains (:host))\n",
		        (unsigned long long)(r->pp_gpu_barrier_ps * 2u));
		fprintf(out, "             (:cal-all     :cost %llu :domains (:all))))\n\n",
		        (unsigned long long)(r->pp_gpu_barrier_ps * 4u));
	} else {
		fprintf(out, ")\n");
		fprintf(out, "  :barriers ((:cal-cpu-fence :cost 1000 :domains (:all))))\n\n");
	}

	/* 3. Declarative buffer-transfer rates (src/core/gfx/bufplan.lisp; fs/byte and fs/call) */
	fprintf(out, "(define-buffer-host :%s\n", r->host_slug);
	if (r->gpu_present) {
		fprintf(out, "  :memories ((:host :where :host :cpu :cached :gpu %s)\n",
		        r->gpu_is_uma ? ":local" : ":remote");
		fprintf(out, "             (:device :where :device :cpu %s :gpu :local))\n",
		        r->gpu_is_uma ? ":cached" : ":none");
		fprintf(out, "  :rates (((:cpu :copy :host) %llu)\n", (unsigned long long)r->bp_cpu_copy_fs_b);
		fprintf(out, "          ((:gpu-copy :host :device) %llu)\n", (unsigned long long)r->bp_h2d_fs_b);
		fprintf(out, "          ((:gpu-copy :device :host) %llu)\n", (unsigned long long)r->bp_d2h_fs_b);
		fprintf(out, "          ((:call :dispatch) %llu))\n", (unsigned long long)r->bp_dispatch_fs);
		fprintf(out, "  :engines ((:cpu-copy) (:gpu-copy) (:gpu-compute))\n");
		fprintf(out, "  :in-flight 2)\n");
	} else {
		fprintf(out, "  :memories ((:host :where :host :cpu :cached :gpu :none))\n");
		fprintf(out, "  :rates (((:cpu :copy :host) %llu))\n", (unsigned long long)r->bp_cpu_copy_fs_b);
		fprintf(out, "  :engines ((:cpu-copy))\n");
		fprintf(out, "  :in-flight 1)\n");
	}
}

static void json_str(FILE *out, const char *s)
{
	fputc('"', out);
	for (; s && *s; s++) {
		unsigned char c = (unsigned char)*s;
		if (c == '"' || c == '\\') {
			fputc('\\', out);
			fputc((int)c, out);
		} else if (c >= 0x20) {
			fputc((int)c, out);
		}
	}
	fputc('"', out);
}

static void emit_json(FILE *out, const cal_result_t *r)
{
	fprintf(out, "{\n");
	fprintf(out, "  \"schema\": \"%s\",\n", PLACECAL_SCHEMA);
	fprintf(out, "  \"host_slug\": "); json_str(out, r->host_slug); fprintf(out, ",\n");
	fprintf(out, "  \"mock\": %s,\n", r->is_mock ? "true" : "false");
	fprintf(out, "  \"cpu\": {\n");
	fprintf(out, "    \"isa\": "); json_str(out, r->cpu_isa); fprintf(out, ",\n");
	fprintf(out, "    \"boost_ghz\": %.4f,\n", r->cpu_ghz);
	fprintf(out, "    \"scalar_gflops\": %.3f,\n", r->cpu_scalar_gflops);
	fprintf(out, "    \"simd_gflops\": %.3f,\n", r->cpu_simd_gflops);
	fprintf(out, "    \"dram_gb_s\": %.3f,\n", r->cpu_dram_gb_s);
	fprintf(out, "    \"ops\": [\n");
	for (int i = 0; i < 7; i++) {
		fprintf(out, "      {\"name\": \"%s\", \"lat_cyc\": %.3f, \"rtp_cyc\": %.3f, \"lat_ns\": %.4f, \"rtp_ns\": %.4f}%s\n",
		        r->ops[i].name, r->ops[i].lat_cyc, r->ops[i].rtp_cyc,
		        r->ops[i].lat_ns, r->ops[i].rtp_ns, (i + 1 < 7) ? "," : "");
	}
	fprintf(out, "    ],\n");
	fprintf(out, "    \"memcpy_sweep\": [\n");
	for (int i = 0; i < PLACECAL_MEM_N; i++) {
		fprintf(out, "      {\"kib\": %u, \"gb_s\": %.3f, \"ns_per_kib\": %.3f}%s\n",
		        r->mem[i].kib, r->mem[i].gb_s, r->mem[i].ns_per_kib,
		        (i + 1 < PLACECAL_MEM_N) ? "," : "");
	}
	fprintf(out, "    ]\n");
	fprintf(out, "  },\n");
	fprintf(out, "  \"gpu\": {\n");
	fprintf(out, "    \"present\": %s", r->gpu_present ? "true" : "false");
	if (r->gpu_present) {
		fprintf(out, ",\n");
		fprintf(out, "    \"name\": "); json_str(out, r->gpu_name); fprintf(out, ",\n");
		fprintf(out, "    \"vendor_id\": \"0x%04x\",\n", r->gpu_vendor_id);
		fprintf(out, "    \"device_id\": \"0x%04x\",\n", r->gpu_device_id);
		fprintf(out, "    \"topology\": \"%s\",\n", r->gpu_is_uma ? "uma" : "discrete");
		fprintf(out, "    \"warp_width\": %u,\n", r->gpu_warp_width);
		fprintf(out, "    \"dispatch_us\": %.3f,\n", r->gpu_dispatch_us);
		fprintf(out, "    \"dispatch_p10_us\": %.3f,\n", r->gpu_dispatch_p10_us);
		fprintf(out, "    \"dispatch_p90_us\": %.3f,\n", r->gpu_dispatch_p90_us);
		fprintf(out, "    \"barrier_us\": %.4f,\n", r->gpu_barrier_us);
		fprintf(out, "    \"gflops\": %.3f,\n", r->gpu_gflops);
		fprintf(out, "    \"warp_fadds_per_s\": %.6e,\n", r->gpu_warp_fadds_per_s);
		fprintf(out, "    \"h2d_fit\": {\"launch_us\": %.3f, \"per_kib_us\": %.5f, \"gb_s\": %.3f},\n",
		        r->h2d_fit.launch_us, r->h2d_fit.per_kib_us, r->h2d_fit.gb_s);
		fprintf(out, "    \"d2h_fit\": {\"launch_us\": %.3f, \"per_kib_us\": %.5f, \"gb_s\": %.3f},\n",
		        r->d2h_fit.launch_us, r->d2h_fit.per_kib_us, r->d2h_fit.gb_s);
		fprintf(out, "    \"transfer_sweep\": [\n");
		for (int i = 0; i < PLACECAL_SWEEP_N; i++) {
			fprintf(out, "      {\"kib\": %u, \"h2d_us\": %.3f, \"d2h_us\": %.3f, \"rt_us\": %.3f}%s\n",
			        r->xfer[i].kib, r->xfer[i].h2d_us, r->xfer[i].d2h_us, r->xfer[i].rt_us,
			        (i + 1 < PLACECAL_SWEEP_N) ? "," : "");
		}
		fprintf(out, "    ],\n");
		fprintf(out, "    \"crossover_64op\": [\n");
		for (int i = 0; i < PLACECAL_CROSS_N; i++) {
			fprintf(out, "      {\"kib\": %u, \"overhead_us\": %.3f, \"items\": %llu}%s\n",
			        r->cross[i].kib, r->cross[i].total_ovh_us,
			        (unsigned long long)r->cross[i].items_64op,
			        (i + 1 < PLACECAL_CROSS_N) ? "," : "");
		}
		fprintf(out, "    ],\n");
		fprintf(out, "    \"legacy_place\": {\"k_ppm\": %llu, \"dispatch_units\": %llu, \"window_units\": %llu}\n",
		        (unsigned long long)r->place_k_ppm,
		        (unsigned long long)r->place_dispatch_units,
		        (unsigned long long)r->place_window_units);
	} else {
		fprintf(out, "\n");
	}
	fprintf(out, "  },\n");
	fprintf(out, "  \"passplan_ps\": {\n");
	fprintf(out, "    \"cpu_item_ps\": %llu,\n", (unsigned long long)r->pp_cpu_item_ps);
	fprintf(out, "    \"cpu_simd_item_ps\": %llu,\n", (unsigned long long)r->pp_cpu_simd_item_ps);
	fprintf(out, "    \"gpu_launch_ps\": %llu,\n", (unsigned long long)r->pp_gpu_launch_ps);
	fprintf(out, "    \"gpu_item_ps\": %llu,\n", (unsigned long long)r->pp_gpu_item_ps);
	fprintf(out, "    \"gpu_barrier_ps\": %llu,\n", (unsigned long long)r->pp_gpu_barrier_ps);
	fprintf(out, "    \"h2d_launch_ps\": %llu,\n", (unsigned long long)r->pp_h2d_launch_ps);
	fprintf(out, "    \"h2d_per_kib_ps\": %llu,\n", (unsigned long long)r->pp_h2d_per_kib_ps);
	fprintf(out, "    \"d2h_launch_ps\": %llu,\n", (unsigned long long)r->pp_d2h_launch_ps);
	fprintf(out, "    \"d2h_per_kib_ps\": %llu\n", (unsigned long long)r->pp_d2h_per_kib_ps);
	fprintf(out, "  }\n");
	fprintf(out, "}\n");
}

static int dump_spv_modules(const char *dir)
{
	size_t n1 = 0, n2 = 0;
	uint32_t *e = build_empty_spv(&n1);
	uint32_t *f = build_fadd_spv(&n2);
	char p1[1024], p2[1024];
	snprintf(p1, sizeof(p1), "%s/empty.spv", dir);
	snprintf(p2, sizeof(p2), "%s/fadd.spv", dir);
	FILE *f1 = fopen(p1, "wb"), *f2 = fopen(p2, "wb");
	int ok = f1 && f2 && fwrite(e, 1, n1, f1) == n1 && fwrite(f, 1, n2, f2) == n2;
	if (f1) fclose(f1);
	if (f2) fclose(f2);
	free(e);
	free(f);
	if (!ok) {
		fprintf(stderr, "placecal: failed to dump SPIR-V to %s\n", dir);
		return 1;
	}
	return 0;
}

static void usage(void)
{
	fprintf(stderr,
		"Usage: placecal [options] [spv-dir]\n"
		"  --format text|lisp|json|all   Output format on stdout (default: text)\n"
		"  --host-name SLUG              Host symbol slug for Lisp/JSON output\n"
		"  --out-lisp FILE               Write declarative Lisp overlay to FILE\n"
		"  --out-json FILE               Write xspe-silicon-cal-v1 JSON to FILE\n"
		"  --spv-dir DIR                 Load empty.spv/fadd.spv from DIR (default: built-in)\n"
		"  --dump-spv DIR                Write built-in SPIR-V probes to DIR and exit\n"
		"  --device IDX|SUBSTR           Select Vulkan physical device by index or name\n"
		"  --allow-cpu-vk                Allow software/CPU Vulkan devices\n"
		"  --cpu-only                    Skip GPU Vulkan probes\n"
		"  --quick                       Shorter probe iterations (~1-2 s)\n"
		"  --mock                        Deterministic reference profile (CI/unit tests)\n");
}

int main(int argc, char **argv)
{
	const char *fmt = "text";
	const char *host_arg = NULL;
	const char *out_lisp = NULL;
	const char *out_json = NULL;
	const char *spv_dir = NULL;
	const char *dump_dir = NULL;
	const char *dev_filter = NULL;
	int allow_cpu_vk = 0, cpu_only = 0, quick = 0, mock = 0;

	for (int i = 1; i < argc; i++) {
		if (strcmp(argv[i], "--format") == 0 && i + 1 < argc) {
			fmt = argv[++i];
		} else if (strcmp(argv[i], "--host-name") == 0 && i + 1 < argc) {
			host_arg = argv[++i];
		} else if (strcmp(argv[i], "--out-lisp") == 0 && i + 1 < argc) {
			out_lisp = argv[++i];
		} else if (strcmp(argv[i], "--out-json") == 0 && i + 1 < argc) {
			out_json = argv[++i];
		} else if (strcmp(argv[i], "--spv-dir") == 0 && i + 1 < argc) {
			spv_dir = argv[++i];
		} else if (strcmp(argv[i], "--dump-spv") == 0 && i + 1 < argc) {
			dump_dir = argv[++i];
		} else if (strcmp(argv[i], "--device") == 0 && i + 1 < argc) {
			dev_filter = argv[++i];
		} else if (strcmp(argv[i], "--allow-cpu-vk") == 0) {
			allow_cpu_vk = 1;
		} else if (strcmp(argv[i], "--cpu-only") == 0) {
			cpu_only = 1;
		} else if (strcmp(argv[i], "--quick") == 0) {
			quick = 1;
		} else if (strcmp(argv[i], "--mock") == 0) {
			mock = 1;
		} else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
			usage();
			return 0;
		} else if (argv[i][0] != '-') {
			spv_dir = argv[i];
		} else {
			fprintf(stderr, "placecal: unknown option %s\n", argv[i]);
			usage();
			return 2;
		}
	}

	if (dump_dir)
		return dump_spv_modules(dump_dir);

	cal_result_t res;
	if (mock) {
		fill_mock_profile(&res);
		if (host_arg)
			sanitize_slug(host_arg, res.host_slug, sizeof(res.host_slug));
	} else {
		memset(&res, 0, sizeof(res));
		snprintf(res.cpu_isa, sizeof(res.cpu_isa), "%s", detect_cpu_isa());
		double hz = bench_core_hz(quick);
		res.cpu_ghz = hz * 1e-9;
		bench_cpu_alu(res.cpu_ghz, quick, &res.ops[0]);
		bench_cpu_imul(res.cpu_ghz, quick, &res.ops[1]);
		bench_cpu_idiv(res.cpu_ghz, quick, &res.ops[2]);
		bench_cpu_fp(res.cpu_ghz, quick, 0, &res.ops[3]);
		bench_cpu_fp(res.cpu_ghz, quick, 1, &res.ops[4]);
		bench_cpu_fp(res.cpu_ghz, quick, 2, &res.ops[5]);
		bench_cpu_simd_fadd(res.cpu_ghz, quick, &res.ops[6], &res.cpu_simd_gflops);
		bench_cpu_memcpy(quick, res.mem);

		if (!cpu_only)
			probe_vulkan_gpu(&res, spv_dir, dev_filter, allow_cpu_vk, quick);

		if (host_arg) {
			sanitize_slug(host_arg, res.host_slug, sizeof(res.host_slug));
		} else if (res.gpu_present) {
			char tmp[320];
			snprintf(tmp, sizeof(tmp), "%s-%s", res.cpu_isa, res.gpu_name);
			sanitize_slug(tmp, res.host_slug, sizeof(res.host_slug));
		} else {
			char tmp[64];
			snprintf(tmp, sizeof(tmp), "%s-cpu", res.cpu_isa);
			sanitize_slug(tmp, res.host_slug, sizeof(res.host_slug));
		}
		derive_costs(&res);
	}

	if (out_lisp) {
		FILE *f = fopen(out_lisp, "w");
		if (!f) {
			perror(out_lisp);
			return 1;
		}
		emit_lisp(f, &res);
		fclose(f);
	}
	if (out_json) {
		FILE *f = fopen(out_json, "w");
		if (!f) {
			perror(out_json);
			return 1;
		}
		emit_json(f, &res);
		fclose(f);
	}

	if (strcmp(fmt, "text") == 0) {
		emit_text(stdout, &res);
	} else if (strcmp(fmt, "lisp") == 0) {
		emit_lisp(stdout, &res);
	} else if (strcmp(fmt, "json") == 0) {
		emit_json(stdout, &res);
	} else if (strcmp(fmt, "all") == 0) {
		emit_text(stdout, &res);
		fprintf(stdout, "\n");
		emit_lisp(stdout, &res);
	} else {
		fprintf(stderr, "placecal: unknown --format '%s' (expected text|lisp|json|all)\n", fmt);
		return 2;
	}
	return 0;
}
