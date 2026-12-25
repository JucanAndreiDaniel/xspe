/* prof.c - host unit test for tools/ctil/resolute/common/prof.h: closed-sum histograms (including table-full overflow),
 * deterministic top-32 ordering, codecache region accounting (blocks vs stubs), safe PPC64 ELFv2 backchain validation
 * (no_chain guard on invalid/mid-prologue frames), and cadence telemetry.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdio.h>

#include "prof.h"

static int failed;

static void is(const char *what, uint64_t got, uint64_t want)
{
	if (got != want) {
		printf("prof: %s: %llu, not %llu\n", what, (unsigned long long)got, (unsigned long long)want);
		failed = 1;
	}
}

/* Synthetic stack image for testing PPC64 ELFv2 backchain validation safely on any host. */
enum { SYNTH_BASE = 0xD0000000u, SYNTH_WORDS = 512u, SYNTH_BYTES = SYNTH_WORDS * 8u };

struct synth_stack {
	uint64_t words[SYNTH_WORDS];
	uint32_t reads;
};

static uint64_t synth_read(void *ctx, uint64_t addr)
{
	struct synth_stack *s = (struct synth_stack *)ctx;
	s->reads++;
	if (addr < SYNTH_BASE || addr + 8u > (uint64_t)SYNTH_BASE + SYNTH_BYTES || (addr & 7u) != 0) {
		printf("prof: out-of-bounds synthetic stack read at 0x%llx!\n", (unsigned long long)addr);
		failed = 1;
		return 0;
	}
	return s->words[(addr - SYNTH_BASE) / 8u];
}

static void synth_put(struct synth_stack *s, uint64_t addr, uint64_t val)
{
	s->words[(addr - SYNTH_BASE) / 8u] = val;
}

static void test_hist_top_and_overflow(void)
{
	static struct lv2_prof p;
	struct prof_entry top[PROF_TOP_N];
	uint32_t i, j, n, outside = 0, top_sum = 0;

	prof_init(&p, 2000u, 0x10000u, 0x200000u, 0x300000u, 0x4301000u, 0x4300000u, SYNTH_BASE,
		  (uint64_t)SYNTH_BASE + SYNTH_BYTES, 1000000ull);

	/* Insert 40 hot keys with distinct counts (top 32 + 8 tail entries) */
	for (i = 0; i < 40u; i++) {
		uint64_t pc = 0x10000u + (uint64_t)i * 4u;
		for (j = 0; j < 40u - i; j++)
			prof_hist_add(&p.self_pc, pc);
	}
	n = prof_top(&p.self_pc, top, PROF_TOP_N, &outside);
	is("top count", n, PROF_TOP_N);
	is("top[0] key", top[0].key, 0x10000u);
	is("top[0] count", top[0].count, 40u);
	is("top[31] count", top[31].count, 9u);
	for (i = 0; i < n; i++)
		top_sum += top[i].count;
	/* tail = 8 + 7 + 6 + 5 + 4 + 3 + 2 + 1 = 36 */
	is("outside top 32", outside, 36u);
	is("closed sum (no overflow)", top_sum + outside, p.self_pc.total);

	/* Fill the remaining slots past PROF_TABLE_SIZE to trigger overflow */
	for (i = 40u; i < PROF_TABLE_SIZE + 25u; i++)
		prof_hist_add(&p.self_pc, 0x10000u + (uint64_t)i * 4u);
	is("table used capped at PROF_TABLE_SIZE", p.self_pc.used, PROF_TABLE_SIZE);
	is("overflow count", p.self_pc.overflow, 25u);
	n = prof_top(&p.self_pc, top, PROF_TOP_N, &outside);
	top_sum = 0;
	for (i = 0; i < n; i++)
		top_sum += top[i].count;
	is("closed sum (with overflow)", top_sum + outside, p.self_pc.total);
}

static void test_regions_and_stack_walk(void)
{
	static struct lv2_prof p;
	struct synth_stack st;
	struct prof_entry top[PROF_TOP_N];
	uint32_t n, outside = 0, top_sum = 0, i;

	memset(&st, 0, sizeof st);
	prof_init(&p, 2000u, 0x10000u, 0x200000u, 0x300000u, 0x4301000u, 0x4300000u, SYNTH_BASE,
		  (uint64_t)SYNTH_BASE + SYNTH_BYTES, 5000000ull);

	/* Valid 3-frame PPC64 ELFv2 chain:
	 *   frame0 @ +0x040 -> next_sp = +0x100, LR @ +0x110 = 0x12340 (host)
	 *   frame1 @ +0x100 -> next_sp = +0x200, LR @ +0x210 = 0x300124 (codecache)
	 *   frame2 @ +0x200 -> next_sp = +0x300, LR @ +0x310 = 0x18000 (host)
	 *   frame3 @ +0x300 -> next_sp = 0 (clean termination) */
	synth_put(&st, SYNTH_BASE + 0x040u, SYNTH_BASE + 0x100u);
	synth_put(&st, SYNTH_BASE + 0x110u, 0x12340u);
	synth_put(&st, SYNTH_BASE + 0x100u, SYNTH_BASE + 0x200u);
	synth_put(&st, SYNTH_BASE + 0x210u, 0x300124u);
	synth_put(&st, SYNTH_BASE + 0x200u, SYNTH_BASE + 0x300u);
	synth_put(&st, SYNTH_BASE + 0x310u, 0x18000u);
	synth_put(&st, SYNTH_BASE + 0x300u, 0u);

	/* Sample 1: host PC with valid 3-frame stack */
	prof_record(&p, 0x14000u, SYNTH_BASE + 0x040u, synth_read, &st);
	is("valid 3-frame chain_frames", p.chain_frames, 3u);
	is("valid sample no_chain", p.no_chain, 0u);

	/* Sample 2: codecache block PC with valid 2-frame stack (starting at +0x100) */
	prof_record(&p, 0x300200u, SYNTH_BASE + 0x100u, synth_read, &st);
	is("2-frame adds chain_frames", p.chain_frames, 5u);

	/* Sample 3: codecache stub PC with SP == 0 -> no_chain */
	prof_record(&p, 0x4300040u, 0u, synth_read, &st);
	is("sp=0 increments no_chain", p.no_chain, 1u);

	/* Sample 4: misaligned SP -> no_chain */
	prof_record(&p, 0x14004u, SYNTH_BASE + 0x048u, synth_read, &st);
	is("misaligned sp increments no_chain", p.no_chain, 2u);

	/* Sample 5: out-of-range SP -> no_chain without touching synth_read */
	{
		uint32_t before = st.reads;
		prof_record(&p, 0x14008u, 0xDEAD0000u, synth_read, &st);
		is("oob sp did not read memory", st.reads, before);
		is("oob sp increments no_chain", p.no_chain, 3u);
	}

	/* Sample 6: non-increasing backchain (cycle) -> no_chain */
	synth_put(&st, SYNTH_BASE + 0x400u, SYNTH_BASE + 0x400u);
	prof_record(&p, 0x1400Cu, SYNTH_BASE + 0x400u, synth_read, &st);
	is("cycle backchain increments no_chain", p.no_chain, 4u);

	/* Sample 7: oversized frame (> 65536) -> no_chain */
	synth_put(&st, SYNTH_BASE + 0x440u, SYNTH_BASE + 0x440u + 0x20000u);
	prof_record(&p, 0x14010u, SYNTH_BASE + 0x440u, synth_read, &st);
	is("huge frame increments no_chain", p.no_chain, 5u);

	/* Sample 8: invalid / out-of-code-range LR (mid-prologue garbage) -> no_chain */
	synth_put(&st, SYNTH_BASE + 0x480u, SYNTH_BASE + 0x4C0u);
	synth_put(&st, SYNTH_BASE + 0x4D0u, 0xBEEFCAFEu);
	prof_record(&p, 0x14014u, SYNTH_BASE + 0x480u, synth_read, &st);
	is("garbage lr increments no_chain", p.no_chain, 6u);

	/* Sample 9: misaligned LR -> no_chain */
	synth_put(&st, SYNTH_BASE + 0x500u, SYNTH_BASE + 0x540u);
	synth_put(&st, SYNTH_BASE + 0x550u, 0x12342u);
	prof_record(&p, 0x14018u, SYNTH_BASE + 0x500u, synth_read, &st);
	is("misaligned lr increments no_chain", p.no_chain, 7u);

	/* Sample 10: valid frame 0, garbage frame 1 -> captures frame 0 caller and stops cleanly */
	synth_put(&st, SYNTH_BASE + 0x600u, SYNTH_BASE + 0x640u);
	synth_put(&st, SYNTH_BASE + 0x650u, 0x12340u);
	synth_put(&st, SYNTH_BASE + 0x640u, 0x12345678u); /* invalid next_sp */
	prof_record(&p, 0x300204u, SYNTH_BASE + 0x600u, synth_read, &st);
	is("partial chain stops after frame 0", p.chain_frames, 6u);
	is("partial chain not no_chain", p.no_chain, 7u);

	/* Verify closed sums across regions, self-PC, and caller-PC */
	is("total samples", p.samples, 10u);
	is("host + cc == samples", p.host_samples + p.cc_samples, p.samples);
	is("cc_samples (2 blocks + 1 stub)", p.cc_samples, 3u);
	is("cc_stub_samples", p.cc_stub_samples, 1u);
	is("caller_pc.total + no_chain == samples", p.caller_pc.total + p.no_chain, p.samples);
	n = prof_top(&p.caller_pc, top, PROF_TOP_N, &outside);
	is("caller top count", n, 2u);
	is("hottest caller is 0x12340 (2 hits)", top[0].key, 0x12340u);
	is("hottest caller count", top[0].count, 2u);
	for (i = 0; i < n; i++)
		top_sum += top[i].count;
	is("caller closed sum", top_sum + outside + p.no_chain, p.samples);

	/* Cadence telemetry */
	p.non_gmem_ticks = 15u;
	p.end_us = 5050000ull; /* 50,000 us elapsed */
	{
		uint64_t el = 0, per_s = 0, per_t = 0;
		prof_cadence(&p, &el, &per_s, &per_t);
		is("cadence elapsed_us", el, 50000ull);
		is("cadence us_per_sample", per_s, 5000ull);
		is("cadence us_per_tick", per_t, 2000ull);
	}
	is("pct 100%", prof_pct_tenths(10u, 10u), 1000u);
	is("pct 33.3%", prof_pct_tenths(1u, 3u), 333u);
	is("pct zero total", prof_pct_tenths(0u, 0u), 0u);
}

int main(void)
{
	test_hist_top_and_overflow();
	test_regions_and_stack_walk();
	if (!failed)
		puts("prof: PASS");
	return failed;
}
