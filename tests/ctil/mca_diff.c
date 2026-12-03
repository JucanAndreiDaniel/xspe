/* mca_diff.c - single-process differential test of tools/ctil/src/mca.c against ucas src/x86mca.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Links tools/ctil/src/mca.c (compiled with -DCTIL_MCA_STANDALONE) together with
 * ucas's src/x86mca.c and src/x86data.c in one process. Runs every x86 uarch
 * (skl, skx, glc, rpl, zen1..4, x86v2..4) on random straight-line blocks, random
 * loops with loop-carried dependencies, and targeted corner cases (empty, single
 * op of every class, unit-bound dividers/gathers, multi-uop dispatch boundaries,
 * XC_NONE placeholders, deep chains, wide fan-outs), checking exact agreement of
 * cycles, latency/port/frontend bounds, uops, busiest port, limiting factor,
 * per-port pressures, and steady-state DAG cost.
 */
#include "mca.h"
#include "calc.h"
#include "report.h"
#include "x86.h"

#include <math.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- minimal runtime & stubs required to link ucas x86data.c + x86mca.c ---- */

struct nodes N;
struct ltab loops;
const struct opinfo opinfo[O_NOPS] = {{NULL, 0, 0}};

void *xmalloc(size_t n)
{
	void *p = malloc(n ? n : 1);
	if (!p) {
		fprintf(stderr, "mca_diff: out of memory\n");
		exit(1);
	}
	return p;
}

void *xcalloc(size_t n, size_t sz)
{
	void *p = calloc(n ? n : 1, sz ? sz : 1);
	if (!p) {
		fprintf(stderr, "mca_diff: out of memory\n");
		exit(1);
	}
	return p;
}

void *xrealloc(void *p, size_t n)
{
	p = realloc(p, n ? n : 1);
	if (!p) {
		fprintf(stderr, "mca_diff: out of memory\n");
		exit(1);
	}
	return p;
}

uint32_t newcap(uint32_t cap, uint32_t need)
{
	uint32_t c = cap ? cap : 16;
	while (c < need)
		c *= 2;
	return c;
}

void sb_puts(struct sbuf *b, const char *s) { (void)b; (void)s; }
void sb_printf(struct sbuf *b, const char *fmt, ...) { (void)b; (void)fmt; }
void sb_clear(struct sbuf *b) { (void)b; }
const char *sb_str(struct sbuf *b) { (void)b; return ""; }
const char *sym_str(uint32_t id) { (void)id; return ""; }
void run_source(const char *src, const char *file, int echo) { (void)src; (void)file; (void)echo; }
void rep_begin(const char *kind) { (void)kind; }
void rep_str(const char *key, const char *s) { (void)key; (void)s; }
void rep_num(const char *key, double v) { (void)key; (void)v; }
void rep_int(const char *key, long long v) { (void)key; (void)v; }
void rep_bool(const char *key, int b) { (void)key; (void)b; }
void rep_list(const char *key) { (void)key; }
void rep_obj(const char *key) { (void)key; }
void rep_end(void) {}
int is_const(nid n) { (void)n; return 0; }
void print_node(struct sbuf *b, nid n, const struct pctx *pc) { (void)b; (void)n; (void)pc; }
const char *shared_str(nid root, size_t cap) { (void)root; (void)cap; return ""; }
void cap_text(struct sbuf *b, size_t from, size_t cap) { (void)b; (void)from; (void)cap; }
uint32_t loop_ent(nid n) { (void)n; return 0; }
uint64_t node_slots(nid n) { (void)n; return 0; }
int int_of(nid n, int64_t *v) { (void)n; (void)v; return 0; }

/* ---- deterministic PRNG ---- */

static uint64_t rng_state = 0x517cc1b727220a95ULL;

static uint32_t rng_u32(void)
{
	uint64_t x = rng_state;
	x ^= x >> 12;
	x ^= x << 25;
	x ^= x >> 27;
	rng_state = x;
	return (uint32_t)((x * 2685821657736338717ULL) >> 32);
}

/* Mirror of x86mca.c's cost_of() so both sides see identical per-op descriptors. */
static struct xcost ucas_cost_of(int ua, int cls, int vw)
{
	const struct xcost *c = xcost_get(ua, cls, vw);
	struct xcost none = {1.0f, 1.0f, 1, 1, 1, 'E'};
	if (!c && vw > 0)
		c = xcost_get(ua, cls, vw - 1);
	if (!c)
		c = xcost_get(ua, cls, VW_X);
	return c ? *c : none;
}

static int ucas_limit_code(const char *s)
{
	if (!s)
		return CTIL_MCA_LIM_LAT;
	if (!strcmp(s, "port pressure"))
		return CTIL_MCA_LIM_PORT;
	if (!strcmp(s, "the front end (dispatch width)"))
		return CTIL_MCA_LIM_FE;
	return CTIL_MCA_LIM_LAT;
}

static int total_checks = 0;
static int total_failures = 0;

static void check_case(const char *tag, int ua, const struct mblock *b)
{
	const struct uarch *u = &uarchs[ua];
	struct ctil_mca_uarch cu;
	struct ctil_mca_insn *ci = NULL;
	struct mres ru;
	struct ctil_mca_res rc, rd;
	uint32_t i;
	int p, k, bad = 0;
	const double eps = 1e-9;

	cu.width = u->width;
	cu.rob = u->rob;
	cu.sched = u->sched;
	cu.nport = u->nport;

	if (b->n > 0) {
		ci = xcalloc(b->n, sizeof *ci);
		for (i = 0; i < b->n; i++) {
			struct xcost xc = ucas_cost_of(ua, b->in[i].cls, b->in[i].vw);
			ci[i].lat = xc.lat;
			ci[i].rtp = xc.rtp;
			ci[i].uops = xc.uops;
			ci[i].nop = (b->in[i].cls == XC_NONE) ? 1 : 0;
			ci[i].ports = xc.ports;
			for (k = 0; k < CTIL_MCA_MAXDEP; k++) {
				ci[i].dep[k] = b->in[i].dep[k];
				ci[i].carried[k] = b->in[i].carried[k];
			}
		}
	}

	mca_run(b, ua, &ru);
	ctil_mca_run(&cu, ci, b->n, b->loop, &rc);
	total_checks++;

	if (fabs(rc.cycles - ru.cycles) > eps) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] cycles: ctil=%.12g ucas=%.12g\n",
		        u->name, tag, b->n, b->loop, rc.cycles, ru.cycles);
		bad = 1;
	}
	if (fabs(rc.lat_bound - ru.lat_bound) > eps) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] lat_bound: ctil=%.12g ucas=%.12g\n",
		        u->name, tag, b->n, b->loop, rc.lat_bound, ru.lat_bound);
		bad = 1;
	}
	if (fabs(rc.port_bound - ru.port_bound) > eps) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] port_bound: ctil=%.12g ucas=%.12g\n",
		        u->name, tag, b->n, b->loop, rc.port_bound, ru.port_bound);
		bad = 1;
	}
	if (fabs(rc.fe_bound - ru.fe_bound) > eps) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] fe_bound: ctil=%.12g ucas=%.12g\n",
		        u->name, tag, b->n, b->loop, rc.fe_bound, ru.fe_bound);
		bad = 1;
	}
	if (fabs(rc.uops - ru.uops) > eps) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] uops: ctil=%.12g ucas=%.12g\n",
		        u->name, tag, b->n, b->loop, rc.uops, ru.uops);
		bad = 1;
	}
	if (rc.busiest != ru.busiest) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] busiest: ctil=%d ucas=%d\n",
		        u->name, tag, b->n, b->loop, rc.busiest, ru.busiest);
		bad = 1;
	}
	if (b->n > 0 && rc.limit != ucas_limit_code(ru.limit)) {
		fprintf(stderr, "DIFF [%s %s n=%u loop=%d] limit: ctil=%d ucas=%s\n",
		        u->name, tag, b->n, b->loop, rc.limit, ru.limit ? ru.limit : "(null)");
		bad = 1;
	}
	for (p = 0; p < CTIL_MCA_MAXPORT; p++) {
		if (fabs(rc.pressure[p] - ru.pressure[p]) > eps) {
			fprintf(stderr, "DIFF [%s %s n=%u loop=%d] pressure[%d]: ctil=%.12g ucas=%.12g\n",
			        u->name, tag, b->n, b->loop, p, rc.pressure[p], ru.pressure[p]);
			bad = 1;
		}
	}

	if (!b->loop) {
		double got = ctil_mca_dag_cost(&cu, ci, b->n, &rd);
		double expect = 0.0;
		if (b->n > 0) {
			double win = u->sched < u->rob ? (double)u->sched : (double)u->rob;
			double ov = ru.uops > 0.0 ? win / ru.uops : 1.0;
			if (ov < 1.0)
				ov = 1.0;
			expect = ru.port_bound;
			if (ru.fe_bound > expect)
				expect = ru.fe_bound;
			if (ru.lat_bound / ov > expect)
				expect = ru.lat_bound / ov;
		}
		if (fabs(got - expect) > eps || fabs(rd.cycles - expect) > eps) {
			fprintf(stderr, "DIFF [%s %s n=%u] dag_cost: ctil=%.12g expect=%.12g\n",
			        u->name, tag, b->n, got, expect);
			bad = 1;
		}
	}

	if (bad)
		total_failures++;
	free(ci);
}

struct cls_vw {
	int cls, vw;
};

static int collect_avail(int ua, struct cls_vw *out, int cap)
{
	int c, vw, n = 0;
	for (c = 1; c < XC_N; c++) {
		for (vw = 0; vw <= VW_Z; vw++) {
			if (xcost_get(ua, c, vw) && n < cap) {
				out[n].cls = c;
				out[n].vw = vw;
				n++;
			}
		}
	}
	return n;
}

static void add_ins(struct mblock *b, int cls, int vw,
                    int32_t d0, int32_t d1, int32_t d2,
                    uint8_t c0, uint8_t c1, uint8_t c2)
{
	mblock_add(b, cls, vw, "", d0, d1, d2);
	b->in[b->n - 1].carried[0] = c0;
	b->in[b->n - 1].carried[1] = c1;
	b->in[b->n - 1].carried[2] = c2;
}

int main(void)
{
	int ua;
	struct cls_vw avail[XC_N * 3];

	x86_init();

	for (ua = 0; ua < UA_N; ua++) {
		int nav = collect_avail(ua, avail, XC_N * 3);
		int t;
		struct mblock b;

		/* 1. Empty block */
		memset(&b, 0, sizeof b);
		check_case("empty", ua, &b);

		/* 2. Single instruction of every available class/width + XC_NONE */
		for (t = 0; t < nav; t++) {
			memset(&b, 0, sizeof b);
			add_ins(&b, avail[t].cls, avail[t].vw, -1, -1, -1, 0, 0, 0);
			check_case("single", ua, &b);
			free(b.in);
		}
		memset(&b, 0, sizeof b);
		add_ins(&b, XC_NONE, VW_X, -1, -1, -1, 0, 0, 0);
		check_case("single-nop", ua, &b);
		free(b.in);

		/* 3. Deep serial chain (latency-bound) */
		memset(&b, 0, sizeof b);
		for (t = 0; t < 16; t++) {
			int cls = (t % 3 == 0) ? XC_IMUL : (t % 3 == 1) ? XC_SHIFT : XC_ALU;
			add_ins(&b, cls, VW_X, t > 0 ? t - 1 : -1, -1, -1, 0, 0, 0);
		}
		check_case("serial-chain", ua, &b);
		free(b.in);

		/* 4. Wide parallel fan-out (frontend & port pressure) */
		memset(&b, 0, sizeof b);
		for (t = 0; t < 24; t++) {
			int cls = (t % 4 == 0) ? XC_SHIFT : (t % 4 == 1) ? XC_CMOV : XC_ALU;
			add_ins(&b, cls, VW_X, -1, -1, -1, 0, 0, 0);
		}
		check_case("wide-parallel", ua, &b);
		free(b.in);

		/* 5. Unit-bound + normal ops competing on ports (DIV64 + IMUL + SHL + ALU) */
		memset(&b, 0, sizeof b);
		add_ins(&b, XC_DIV64, VW_X, -1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_ALU, VW_X, -1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_IMUL, VW_X, 1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_SHIFT, VW_X, 1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_DIV32, VW_X, 2, 3, -1, 0, 0, 0);
		add_ins(&b, XC_ALU, VW_X, 0, 4, -1, 0, 0, 0);
		check_case("unit-bound-mix", ua, &b);
		free(b.in);

		/* 6. Multi-uop dispatch boundary (SHIFTCL / LOCK after ALU) */
		memset(&b, 0, sizeof b);
		add_ins(&b, XC_ALU, VW_X, -1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_ALU, VW_X, -1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_SHIFTCL, VW_X, 0, 1, -1, 0, 0, 0);
		add_ins(&b, XC_LOCK, VW_X, 2, -1, -1, 0, 0, 0);
		add_ins(&b, XC_ALU, VW_X, 3, -1, -1, 0, 0, 0);
		check_case("dispatch-boundary", ua, &b);
		free(b.in);

		/* 7. Loop with loop-carried recurrence + port pressure */
		memset(&b, 0, sizeof b);
		b.loop = 1;
		add_ins(&b, XC_ALU, VW_X, 0, -1, -1, 1, 0, 0);
		add_ins(&b, XC_IMUL, VW_X, 0, 1, -1, 0, 1, 0);
		add_ins(&b, XC_SHIFT, VW_X, 1, -1, -1, 0, 0, 0);
		add_ins(&b, XC_BR, VW_X, 0, -1, -1, 0, 0, 0);
		check_case("loop-recurrence", ua, &b);
		free(b.in);

		/* 8. 50 random straight-line blocks */
		for (t = 0; t < 50; t++) {
			uint32_t len = 1 + (rng_u32() % 28), i;
			memset(&b, 0, sizeof b);
			for (i = 0; i < len; i++) {
				int cls, vw;
				int32_t d[3] = {-1, -1, -1};
				int k;
				if ((rng_u32() % 16) == 0) {
					cls = XC_NONE;
					vw = VW_X;
				} else {
					int ix = (int)(rng_u32() % (uint32_t)nav);
					cls = avail[ix].cls;
					vw = avail[ix].vw;
				}
				for (k = 0; k < 3; k++) {
					if (i > 0 && (rng_u32() % 3) != 0)
						d[k] = (int32_t)(rng_u32() % i);
				}
				add_ins(&b, cls, vw, d[0], d[1], d[2], 0, 0, 0);
			}
			check_case("rand-block", ua, &b);
			free(b.in);
		}

		/* 9. 20 random loops with intra-iteration and loop-carried deps */
		for (t = 0; t < 20; t++) {
			uint32_t len = 1 + (rng_u32() % 14), i;
			memset(&b, 0, sizeof b);
			b.loop = 1;
			for (i = 0; i < len; i++) {
				int ix = (int)(rng_u32() % (uint32_t)nav);
				int cls = ((rng_u32() % 20) == 0) ? XC_NONE : avail[ix].cls;
				int vw = avail[ix].vw;
				int32_t d[3] = {-1, -1, -1};
				uint8_t car[3] = {0, 0, 0};
				int k;
				for (k = 0; k < 3; k++) {
					uint32_t r = rng_u32() % 5;
					if (r == 0) {
						d[k] = (int32_t)(rng_u32() % len);
						car[k] = 1;
					} else if (r <= 2 && i > 0) {
						d[k] = (int32_t)(rng_u32() % i);
						car[k] = 0;
					}
				}
				add_ins(&b, cls, vw, d[0], d[1], d[2], car[0], car[1], car[2]);
			}
			check_case("rand-loop", ua, &b);
			free(b.in);
		}
	}

	printf("ctil_mca_diff: %d cases across %d uarchs, %d failures\n",
	       total_checks, UA_N, total_failures);
	return total_failures ? 1 : 0;
}
