/* stoke_test.c - standalone C99 unit tests for tools/ctil/src/stoke.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "stoke.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fail_count = 0;

static void check(int cond, const char *msg)
{
	if (!cond) {
		fprintf(stderr, "FAIL: %s\n", msg);
		fail_count++;
	}
}

static void test_exp_neg(void)
{
	const double ds[] = {0.0, 0.25, 0.5, 0.693147, 1.0, 2.0, 4.0, 8.0, 12.0};
	uint32_t prev = 0xFFFFFFFFu;
	size_t i;

	check(ctil_stoke_exp_neg_u32(0u) == 0xFFFFFFFFu, "exp_neg(0) == UINT32_MAX");
	check(ctil_stoke_exp_neg_u32(1441792u) == 0u, "exp_neg(22.0) == 0");

	for (i = 0; i < sizeof(ds) / sizeof(ds[0]); i++) {
		uint32_t d_q16 = (uint32_t)(ds[i] * 65536.0 + 0.5);
		uint32_t got_u = ctil_stoke_exp_neg_u32(d_q16);
		double got = (double)got_u / 4294967296.0;
		double want = exp(-ds[i]);
		double err = fabs(got - want);
		check(got_u <= prev, "exp_neg_u32 monotone non-increasing");
		check(err <= 0.005, "exp_neg_u32 within 0.005 of exp(-d)");
		prev = got_u;
	}
}

static void test_run_and_shift_bad(void)
{
	struct ctil_stoke_prog p;
	uint64_t in[2];
	int bad;
	uint64_t r;

	/* SAR negative 32-bit value: 0x80000000 >> 4 == 0xF8000000 */
	memset(&p, 0, sizeof p);
	p.in[0].op = ST_SO_SAR;
	p.in[0].a.kind = 0; p.in[0].a.ix = 0;
	p.in[0].b.kind = 2; p.in[0].b.k = 4;
	in[0] = 0x80000000ULL;
	bad = 0;
	r = ctil_stoke_run(&p, 1, 32, in, &bad);
	check(!bad && r == 0xF8000000ULL, "SAR 32-bit sign extension");

	/* Shift >= width must set bad = 1 and add width*COST_UNIT penalty */
	p.in[0].op = ST_SO_SHL;
	p.in[0].b.k = 32;
	bad = 0;
	r = ctil_stoke_run(&p, 1, 32, in, &bad);
	check(bad == 1 && r == 0ULL, "SHL by width sets bad=1");

	{
		struct ctil_stoke_cfg cfg;
		uint32_t dist = 0, perf = 0, total;
		ctil_stoke_cfg_defaults(&cfg, 32, 1);
		cfg.len = 1;
		cfg.nt = 1;
		cfg.tin[0][0] = 0x12345678ULL;
		cfg.tout[0] = 0ULL; /* matches r==0, so only bad penalty contributes to dist */
		ctil_stoke_cfg_prepare(&cfg);
		total = ctil_stoke_cost(&cfg, &p, &dist, &perf, NULL);
		check(dist == 32u && total == (8u * CTIL_ST_COST_UNIT) + 32u * CTIL_ST_COST_UNIT + perf,
		      "bad shift adds width penalty to distance");
	}

	/* BMI1 ops: ANDN, BLSR, BLSI, BLSMSK */
	memset(&p, 0, sizeof p);
	in[0] = 0xF0F0ULL;
	in[1] = 0x0FF0ULL;
	p.in[0].op = ST_SO_ANDN;
	p.in[0].a.kind = 0; p.in[0].a.ix = 0;
	p.in[0].b.kind = 0; p.in[0].b.ix = 1;
	bad = 0;
	r = ctil_stoke_run(&p, 1, 16, in, &bad);
	check(!bad && r == ((~0xF0F0ULL & 0x0FF0ULL) & 0xFFFFULL), "ANDN 16-bit");

	in[0] = 0x00A8ULL; /* 10101000b -> lowest set bit 0x0008 */
	p.in[0].op = ST_SO_BLSR;
	r = ctil_stoke_run(&p, 1, 16, in, &bad);
	check(!bad && r == 0x00A0ULL, "BLSR clears lowest set bit");
	p.in[0].op = ST_SO_BLSI;
	r = ctil_stoke_run(&p, 1, 16, in, &bad);
	check(!bad && r == 0x0008ULL, "BLSI isolates lowest set bit");
	p.in[0].op = ST_SO_BLSMSK;
	r = ctil_stoke_run(&p, 1, 16, in, &bad);
	check(!bad && r == 0x000FULL, "BLSMSK mask up to lowest set bit");

	/* Signed comparison LTS and SEL */
	in[0] = 0xFFFFFFFFULL; /* -1 in 32-bit */
	in[1] = 1ULL;
	p.in[0].op = ST_SO_LTS;
	p.in[0].a.kind = 0; p.in[0].a.ix = 0;
	p.in[0].b.kind = 0; p.in[0].b.ix = 1;
	p.in[1].op = ST_SO_SEL;
	p.in[1].a.kind = 1; p.in[1].a.ix = 0;
	p.in[1].b.kind = 2; p.in[1].b.k = 42ULL;
	p.in[1].c.kind = 2; p.in[1].c.k = 99ULL;
	bad = 0;
	r = ctil_stoke_run(&p, 2, 32, in, &bad);
	check(!bad && r == 42ULL, "LTS + SEL signed comparison");
}

static void test_live_dce(void)
{
	struct ctil_stoke_prog p;
	struct ctil_stoke_ins live[CTIL_ST_MAXLEN];
	struct ctil_stoke_cfg cfg;
	int n, live_n = 0;
	uint32_t perf;

	memset(&p, 0, sizeof p);
	/* slot 0: dead MUL (cost 3) */
	p.in[0].op = ST_SO_MUL;
	p.in[0].a.kind = 0; p.in[0].a.ix = 0;
	p.in[0].b.kind = 0; p.in[0].b.ix = 0;
	/* slot 1: live ADD x, 1 */
	p.in[1].op = ST_SO_ADD;
	p.in[1].a.kind = 0; p.in[1].a.ix = 0;
	p.in[1].b.kind = 2; p.in[1].b.k = 1;
	/* slot 2: UNUSED */
	p.in[2].op = ST_SO_UNUSED;
	/* slot 3: dead XOR */
	p.in[3].op = ST_SO_XOR;
	p.in[3].a.kind = 1; p.in[3].a.ix = 0;
	p.in[3].b.kind = 2; p.in[3].b.k = 7;
	/* slot 4: live SHL t1, 2 */
	p.in[4].op = ST_SO_SHL;
	p.in[4].a.kind = 1; p.in[4].a.ix = 1;
	p.in[4].b.kind = 2; p.in[4].b.k = 2;

	n = ctil_stoke_live(&p, 5, 32, live);
	check(n == 2, "sp_live compacts 5 slots to 2 live ops");
	check(live[0].op == ST_SO_ADD && live[1].op == ST_SO_SHL, "sp_live preserves op order");
	check(live[1].a.kind == 1 && live[1].a.ix == 0, "sp_live renumbers temp index 1 -> 0");

	ctil_stoke_cfg_defaults(&cfg, 32, 1);
	perf = ctil_stoke_perf(&p, 5, 32, cfg.op_cost, &live_n);
	check(live_n == 2 && perf == 2u * CTIL_ST_COST_UNIT,
	      "sp_perf ignores dead MUL and counts only live ops");
}

static void test_metropolis_reject(void)
{
	struct ctil_stoke_cfg cfg;
	struct ctil_stoke_chain_out out;
	int t;

	ctil_stoke_cfg_defaults(&cfg, 32, 1);
	cfg.len = 4;
	cfg.steps = 600u;
	cfg.nchains = 1u;
	cfg.beta_q10 = 4096u; /* beta = 4.0: strongly rejects distance increases */
	cfg.seed = 0x1122334455667788ULL;
	cfg.has_start = 1;
	cfg.start_prog.in[0].op = ST_SO_ADD;
	cfg.start_prog.in[0].a.kind = 0; cfg.start_prog.in[0].a.ix = 0;
	cfg.start_prog.in[0].b.kind = 0; cfg.start_prog.in[0].b.ix = 0;
	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t x = (uint64_t)t * 0x01020305ULL + 3ULL;
		cfg.tin[t][0] = x & 0xFFFFFFFFULL;
		cfg.tout[t] = (x + x) & 0xFFFFFFFFULL;
	}
	ctil_stoke_cfg_prepare(&cfg);
	ctil_stoke_run_chain_cpu(&cfg, 0u, &out);
	check(out.proposals == 600u, "metropolis ran 600 proposals");
	check(out.accepted < 540u, "metropolis rejects worse proposals (not always-accept)");
	check(out.found == 1u && out.best_perf <= CTIL_ST_COST_UNIT, "metropolis preserves dist==0");
}

static void test_synth_and_determinism(void)
{
	struct ctil_stoke_cfg cfg;
	struct ctil_stoke_result r1, r2;
	int t;

	/* 1. Synthesize BLSR: x & (x - 1) at 32 bits */
	ctil_stoke_cfg_defaults(&cfg, 32, 1);
	cfg.len = 4;
	cfg.steps = 6000u;
	cfg.nchains = 8u;
	cfg.seed = 0xCAFEBABE12345678ULL;
	cfg.bmi1 = 1;
	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t x = (t == 0) ? 0ULL : ((uint64_t)t * 0x12345679ULL + (1ULL << (t & 15)));
		x &= 0xFFFFFFFFULL;
		cfg.tin[t][0] = x;
		cfg.tout[t] = (x & (x - 1ULL)) & 0xFFFFFFFFULL;
	}
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_CPU, &r1);
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_CPU, &r2);

	check(r1.backend_used == CTIL_STOKE_USED_CPU, "CPU backend reported");
	check(r1.proposals == r2.proposals && r1.accepted == r2.accepted &&
	      r1.zeros == r2.zeros && r1.nhits == r2.nhits,
	      "deterministic replay with fixed seed");
	check(r1.nhits > 0 && r1.hits[0].live_n == 1 && r1.hits[0].perf == CTIL_ST_COST_UNIT,
	      "synthesized 1-op BLSR from scratch");
	if (r1.nhits > 0) {
		int ok = 1;
		for (t = 0; t < 16; t++) {
			uint64_t in[1];
			int bad = 0;
			in[0] = (0x98765431ULL * (uint64_t)(t + 1)) & 0xFFFFFFFFULL;
			if (ctil_stoke_run(&r1.hits[0].live_prog, r1.hits[0].live_n, 32, in, &bad) !=
			    ((in[0] & (in[0] - 1ULL)) & 0xFFFFFFFFULL) || bad)
				ok = 0;
		}
		check(ok, "synthesized BLSR agrees on 16 unseen inputs");
	}

	/* 2. Synthesize ANDN: ~a & b at 64 bits */
	ctil_stoke_cfg_defaults(&cfg, 64, 2);
	cfg.len = 4;
	cfg.steps = 6000u;
	cfg.nchains = 8u;
	cfg.seed = 0xDEADBEEF87654321ULL;
	cfg.bmi1 = 1;
	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t a = (uint64_t)t * 0x1020304050607081ULL;
		uint64_t b = (uint64_t)(t + 3) * 0xFEDCBA9876543213ULL;
		cfg.tin[t][0] = a;
		cfg.tin[t][1] = b;
		cfg.tout[t] = (~a) & b;
	}
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_CPU, &r1);
	check(r1.nhits > 0 && r1.hits[0].live_n == 1 && r1.hits[0].perf == CTIL_ST_COST_UNIT,
	      "synthesized 1-op ANDN at 64 bits from scratch");

	/* 3. Optimization compression: bloated 5-op 4*x -> 1-op x << 2 */
	ctil_stoke_cfg_defaults(&cfg, 64, 1);
	cfg.len = 6;
	cfg.steps = 6000u;
	cfg.nchains = 8u;
	cfg.seed = 0x4242424212345678ULL;
	cfg.has_start = 1;
	/* t0 = x + x; t1 = t0 + x; t2 = t1 + x; t3 = t2 ^ 0; t4 = t3 + 0 */
	cfg.start_prog.in[0].op = ST_SO_ADD;
	cfg.start_prog.in[0].a.kind = 0; cfg.start_prog.in[0].a.ix = 0;
	cfg.start_prog.in[0].b.kind = 0; cfg.start_prog.in[0].b.ix = 0;
	cfg.start_prog.in[1].op = ST_SO_ADD;
	cfg.start_prog.in[1].a.kind = 1; cfg.start_prog.in[1].a.ix = 0;
	cfg.start_prog.in[1].b.kind = 0; cfg.start_prog.in[1].b.ix = 0;
	cfg.start_prog.in[2].op = ST_SO_ADD;
	cfg.start_prog.in[2].a.kind = 1; cfg.start_prog.in[2].a.ix = 1;
	cfg.start_prog.in[2].b.kind = 0; cfg.start_prog.in[2].b.ix = 0;
	cfg.start_prog.in[3].op = ST_SO_XOR;
	cfg.start_prog.in[3].a.kind = 1; cfg.start_prog.in[3].a.ix = 2;
	cfg.start_prog.in[3].b.kind = 2; cfg.start_prog.in[3].b.k = 0;
	cfg.start_prog.in[4].op = ST_SO_ADD;
	cfg.start_prog.in[4].a.kind = 1; cfg.start_prog.in[4].a.ix = 3;
	cfg.start_prog.in[4].b.kind = 2; cfg.start_prog.in[4].b.k = 0;
	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t x = (uint64_t)t * 0x0123456789ABCDEFULL + 5ULL;
		cfg.tin[t][0] = x;
		cfg.tout[t] = x * 4ULL;
	}
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_CPU, &r1);
	check(r1.nhits > 0 && r1.hits[0].live_n == 1 && r1.hits[0].perf <= CTIL_ST_COST_UNIT,
	      "compressed bloated 5-op 4*x seed to 1-op program");
}

int main(void)
{
	test_exp_neg();
	test_run_and_shift_bad();
	test_live_dce();
	test_metropolis_reject();
	test_synth_and_determinism();

	if (fail_count != 0) {
		fprintf(stderr, "ctil_stoke_test: %d failures\n", fail_count);
		return 1;
	}
	printf("ctil_stoke_test: all tests passed\n");
	return 0;
}
