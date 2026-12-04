/* stoke.c - STOKE-style MCMC superoptimizer (port of ucas src/stoch.c)
 * with bit-exact CPU reference and Vulkan GPU-parallel chain dispatch.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "stoke.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef CTIL_STOKE_STANDALONE
#include "lisp.h"
#endif

static const char *const st_op_names[ST_SO_N] = {
	"UNUSED", "ADD", "SUB", "MUL", "AND", "OR", "XOR",
	"SHL", "SHR", "SAR", "NOT", "NEG",
	"ANDN", "BLSR", "BLSI", "BLSMSK",
	"LTU", "LTS", "EQ", "SEL"
};

static const uint64_t st_default_pool[] = {
	0ULL, 1ULL, 2ULL, 3ULL, 4ULL, 5ULL, 7ULL, 8ULL,
	15ULL, 16ULL, 31ULL, 32ULL, 63ULL, 64ULL, 127ULL, 255ULL,
	0x5555555555555555ULL, 0x3333333333333333ULL,
	0x0f0f0f0f0f0f0f0fULL, 0xffffULL, ~0ULL, 0x0101010101010101ULL
};

uint64_t ctil_stoke_wmask(int width)
{
	if (width <= 0)
		return 0ULL;
	if (width >= 64)
		return ~0ULL;
	return ((uint64_t)1ULL << width) - 1ULL;
}

int64_t ctil_stoke_sext(uint64_t v, int width)
{
	uint64_t m = ctil_stoke_wmask(width);
	v &= m;
	if (width <= 0 || width >= 64)
		return (int64_t)v;
	if (v & ((uint64_t)1ULL << (width - 1)))
		v |= ~m;
	return (int64_t)v;
}

int ctil_stoke_op_arity(uint8_t op)
{
	switch (op) {
	case ST_SO_NOT:
	case ST_SO_NEG:
	case ST_SO_BLSR:
	case ST_SO_BLSI:
	case ST_SO_BLSMSK:
		return 1;
	case ST_SO_SEL:
		return 3;
	case ST_SO_UNUSED:
		return 0;
	default:
		return 2;
	}
}

const char *ctil_stoke_op_name(uint8_t op)
{
	if (op >= ST_SO_N)
		return "?";
	return st_op_names[op];
}

uint64_t ctil_stoke_xorshift64s(uint64_t *st)
{
	uint64_t x = *st;
	if (x == 0ULL)
		x = 0x9e3779b97f4a7c15ULL;
	x ^= x >> 12;
	x ^= x << 25;
	x ^= x >> 27;
	*st = x;
	return x * 0x2545F4914F6CDD1DULL;
}

static uint32_t st_rng32(uint64_t *st)
{
	return (uint32_t)(ctil_stoke_xorshift64s(st) >> 32);
}

/* Pure uint32_t bit-exact approximation of floor(exp(-d) * 2^32) where
 * d = d_q16 / 65536. Identical on CPU and GLSL 450 Vulkan compute shader. */
uint32_t ctil_stoke_exp_neg_u32(uint32_t d_q16)
{
	uint32_t q, k, f, x, x2, x3, x4, x5, val;
	if (d_q16 == 0u)
		return 0xFFFFFFFFu;
	if (d_q16 >= 1441792u) /* 22.0 in Q16.16: exp(-22) < 2^-31.7 */
		return 0u;
	/* d * log2(e) in Q16.16: log2(e) * 65536 = 94548 */
	q = (uint32_t)(((uint64_t)d_q16 * 94548ULL) >> 16);
	k = q >> 16;
	if (k >= 32u)
		return 0u;
	f = q & 0xFFFFu;
	/* x = f * ln(2) in Q0.16 (ln(2) * 65536 = 45426) */
	x = (f * 45426u) >> 16;
	x2 = (x * x) >> 16;
	x3 = (x2 * x) >> 16;
	x4 = (x3 * x) >> 16;
	x5 = (x4 * x) >> 16;
	val = 65536u - x + (x2 >> 1) - (x3 / 6u) + (x4 / 24u) - (x5 / 120u);
	if (k == 0u)
		return (val >= 65536u) ? 0xFFFFFFFFu : (val << 16);
	return (val << 15) >> (k - 1u);
}

static uint32_t st_popc64(uint64_t v)
{
	uint32_t n = 0;
	while (v != 0ULL) {
		v &= v - 1ULL;
		n++;
	}
	return n;
}

static uint64_t st_opnd_val(const struct ctil_stoke_opnd *o,
                            const uint64_t *in, const uint64_t *tmp)
{
	if (o->kind == 0)
		return in[o->ix];
	if (o->kind == 1)
		return tmp[o->ix];
	return o->k;
}

uint64_t ctil_stoke_run(const struct ctil_stoke_prog *p, int len, int width,
                        const uint64_t *in, int *bad)
{
	uint64_t tmp[CTIL_ST_MAXLEN];
	uint64_t out = 0ULL;
	uint64_t m = ctil_stoke_wmask(width);
	int i;

	for (i = 0; i < len; i++) {
		const struct ctil_stoke_ins *I = &p->in[i];
		uint64_t a, b, c;
		if (I->op == ST_SO_UNUSED) {
			tmp[i] = 0ULL;
			continue;
		}
		a = st_opnd_val(&I->a, in, tmp) & m;
		b = st_opnd_val(&I->b, in, tmp) & m;
		c = st_opnd_val(&I->c, in, tmp) & m;
		switch (I->op) {
		case ST_SO_ADD:    a = a + b; break;
		case ST_SO_SUB:    a = a - b; break;
		case ST_SO_MUL:    a = a * b; break;
		case ST_SO_AND:    a = a & b; break;
		case ST_SO_OR:     a = a | b; break;
		case ST_SO_XOR:    a = a ^ b; break;
		case ST_SO_SHL:
			if (b >= (uint64_t)width) {
				*bad = 1;
				a = 0ULL;
			} else {
				a = a << (unsigned)b;
			}
			break;
		case ST_SO_SHR:
			if (b >= (uint64_t)width) {
				*bad = 1;
				a = 0ULL;
			} else {
				a = a >> (unsigned)b;
			}
			break;
		case ST_SO_SAR:
			if (b >= (uint64_t)width) {
				*bad = 1;
				a = 0ULL;
			} else {
				int64_t sa = ctil_stoke_sext(a, width);
				unsigned sh = (unsigned)b;
				if (sh == 0u) {
					a = (uint64_t)sa;
				} else if (sa < 0) {
					a = ((uint64_t)sa >> sh) | (~0ULL << (64u - sh));
				} else {
					a = (uint64_t)sa >> sh;
				}
			}
			break;
		case ST_SO_NOT:    a = ~a; break;
		case ST_SO_NEG:    a = 0ULL - a; break;
		case ST_SO_ANDN:   a = (~a) & b; break;
		case ST_SO_BLSR:   a = a & (a - 1ULL); break;
		case ST_SO_BLSI:   a = a & (0ULL - a); break;
		case ST_SO_BLSMSK: a = a ^ (a - 1ULL); break;
		case ST_SO_LTU:    a = (a < b) ? 1ULL : 0ULL; break;
		case ST_SO_LTS:    a = (ctil_stoke_sext(a, width) < ctil_stoke_sext(b, width)) ? 1ULL : 0ULL; break;
		case ST_SO_EQ:     a = (a == b) ? 1ULL : 0ULL; break;
		case ST_SO_SEL:    a = (a != 0ULL) ? b : c; break;
		default:           a = 0ULL; break;
		}
		tmp[i] = out = a & m;
	}
	return out & m;
}

int ctil_stoke_live(const struct ctil_stoke_prog *p, int len, int width,
                    struct ctil_stoke_ins *out)
{
	uint8_t live[CTIL_ST_MAXLEN];
	int map[CTIL_ST_MAXLEN];
	uint64_t m = ctil_stoke_wmask(width);
	int i, q, last = -1, n = 0;

	memset(live, 0, sizeof live);
	memset(map, 0, sizeof map);
	for (i = 0; i < len; i++) {
		if (p->in[i].op != ST_SO_UNUSED)
			last = i;
	}
	if (last < 0)
		return 0;
	live[last] = 1;
	for (i = last; i >= 0; i--) {
		const struct ctil_stoke_ins *I = &p->in[i];
		int ar;
		if (!live[i])
			continue;
		ar = ctil_stoke_op_arity(I->op);
		for (q = 0; q < ar; q++) {
			const struct ctil_stoke_opnd *o = (q == 0) ? &I->a : (q == 1) ? &I->b : &I->c;
			if (o->kind == 1 && (int)o->ix < i && p->in[o->ix].op != ST_SO_UNUSED)
				live[o->ix] = 1;
		}
	}
	for (i = 0; i <= last; i++) {
		struct ctil_stoke_ins ins;
		int ar;
		if (!live[i])
			continue;
		memset(&ins, 0, sizeof ins);
		ins.op = p->in[i].op;
		ar = ctil_stoke_op_arity(ins.op);
		for (q = 0; q < ar; q++) {
			const struct ctil_stoke_opnd *s = (q == 0) ? &p->in[i].a : (q == 1) ? &p->in[i].b : &p->in[i].c;
			struct ctil_stoke_opnd *d = (q == 0) ? &ins.a : (q == 1) ? &ins.b : &ins.c;
			if (s->kind == 0) {
				d->kind = 0;
				d->ix = s->ix;
			} else if (s->kind == 1 && (int)s->ix < i && p->in[s->ix].op != ST_SO_UNUSED) {
				d->kind = 1;
				d->ix = (uint8_t)map[s->ix];
			} else {
				d->kind = 2;
				d->k = (s->kind == 2) ? (s->k & m) : 0ULL;
			}
		}
		map[i] = n;
		out[n++] = ins;
	}
	return n;
}

uint32_t ctil_stoke_perf(const struct ctil_stoke_prog *p, int len, int width,
                         const uint32_t *op_cost, int *live_n_out)
{
	struct ctil_stoke_ins live[CTIL_ST_MAXLEN];
	int n = ctil_stoke_live(p, len, width, live);
	uint32_t perf = 0u;
	int i;

	for (i = 0; i < n; i++)
		perf += op_cost[live[i].op];
	if (live_n_out != NULL)
		*live_n_out = n;
	return perf;
}

uint32_t ctil_stoke_cost(const struct ctil_stoke_cfg *cfg,
                         const struct ctil_stoke_prog *p,
                         uint32_t *dist_out, uint32_t *perf_out, int *live_n_out)
{
	uint32_t d = 0u;
	uint32_t d_ticks = 0u;
	uint32_t perf;
	int t;

	for (t = 0; t < cfg->nt; t++) {
		int bad = 0;
		uint64_t got = ctil_stoke_run(p, cfg->len, cfg->width, cfg->tin[t], &bad);
		d += st_popc64(got ^ cfg->tout[t]);
		if (bad)
			d += (uint32_t)cfg->width;
	}
	perf = ctil_stoke_perf(p, cfg->len, cfg->width, cfg->op_cost, live_n_out);
	if (d > 0u) {
		uint32_t nt = (cfg->nt > 0) ? (uint32_t)cfg->nt : 1u;
		/* Per-test distance keeps Metropolis well-tempered across nt; the 8-unit barrier
		 * cancels between dist>0 states and favors dist==0 over dist>0 while perf diff
		 * stays below 8 units + ceil(d*unit/nt) (best-program selection requires dist==0). */
		d_ticks = (8u * CTIL_ST_COST_UNIT) + ((d * CTIL_ST_COST_UNIT + nt - 1u) / nt);
	}
	if (dist_out != NULL)
		*dist_out = d;
	if (perf_out != NULL)
		*perf_out = perf;
	return d_ticks + perf;
}

void ctil_stoke_pack_prog(const struct ctil_stoke_prog *p, uint32_t out[CTIL_ST_MAXLEN * 8])
{
	int i;
	for (i = 0; i < CTIL_ST_MAXLEN; i++) {
		const struct ctil_stoke_ins *I = &p->in[i];
		uint32_t *w = &out[i * 8];
		w[0] = (uint32_t)I->op
		     | ((uint32_t)I->a.kind << 8)
		     | ((uint32_t)I->a.ix << 16)
		     | ((uint32_t)I->b.kind << 24);
		w[1] = (uint32_t)I->b.ix
		     | ((uint32_t)I->c.kind << 8)
		     | ((uint32_t)I->c.ix << 16);
		w[2] = (uint32_t)(I->a.k & 0xFFFFFFFFu);
		w[3] = (uint32_t)(I->a.k >> 32);
		w[4] = (uint32_t)(I->b.k & 0xFFFFFFFFu);
		w[5] = (uint32_t)(I->b.k >> 32);
		w[6] = (uint32_t)(I->c.k & 0xFFFFFFFFu);
		w[7] = (uint32_t)(I->c.k >> 32);
	}
}

void ctil_stoke_unpack_prog(const uint32_t in[CTIL_ST_MAXLEN * 8], struct ctil_stoke_prog *p)
{
	int i;
	memset(p, 0, sizeof *p);
	for (i = 0; i < CTIL_ST_MAXLEN; i++) {
		const uint32_t *w = &in[i * 8];
		struct ctil_stoke_ins *I = &p->in[i];
		I->op     = (uint8_t)(w[0] & 0xFFu);
		I->a.kind = (uint8_t)((w[0] >> 8) & 0xFFu);
		I->a.ix   = (uint8_t)((w[0] >> 16) & 0xFFu);
		I->b.kind = (uint8_t)((w[0] >> 24) & 0xFFu);
		I->b.ix   = (uint8_t)(w[1] & 0xFFu);
		I->c.kind = (uint8_t)((w[1] >> 8) & 0xFFu);
		I->c.ix   = (uint8_t)((w[1] >> 16) & 0xFFu);
		I->a.k    = (uint64_t)w[2] | ((uint64_t)w[3] << 32);
		I->b.k    = (uint64_t)w[4] | ((uint64_t)w[5] << 32);
		I->c.k    = (uint64_t)w[6] | ((uint64_t)w[7] << 32);
	}
}

void ctil_stoke_cfg_defaults(struct ctil_stoke_cfg *cfg, int width, int np)
{
	int i;
	memset(cfg, 0, sizeof *cfg);
	cfg->width = (width >= 1 && width <= 64) ? width : 64;
	cfg->np = (np >= 1 && np <= CTIL_ST_MAXP) ? np : 1;
	cfg->len = 6;
	cfg->steps = 4000u;
	cfg->nchains = 8u;
	cfg->beta_q10 = 1024u; /* 1.0 */
	cfg->seed = 0x570CE123456789ABULL;
	cfg->bmi1 = 1;
	cfg->cmp_ops = 0;
	for (i = 0; i < ST_SO_N; i++)
		cfg->op_cost[i] = CTIL_ST_COST_UNIT; /* 1.0 cycle */
	cfg->op_cost[ST_SO_UNUSED] = 0u;
	cfg->op_cost[ST_SO_MUL] = 3u * CTIL_ST_COST_UNIT; /* 3.0 cycles */
	cfg->op_cost[ST_SO_SEL] = 2u * CTIL_ST_COST_UNIT; /* 2.0 cycles */
}

void ctil_stoke_cfg_prepare(struct ctil_stoke_cfg *cfg)
{
	int i, n = 0;
	size_t pi;
	if (cfg->width < 1) cfg->width = 1;
	if (cfg->width > 64) cfg->width = 64;
	if (cfg->np < 1) cfg->np = 1;
	if (cfg->np > CTIL_ST_MAXP) cfg->np = CTIL_ST_MAXP;
	if (cfg->nt < 0) cfg->nt = 0;
	if (cfg->nt > CTIL_ST_MAXT) cfg->nt = CTIL_ST_MAXT;
	if (cfg->len < 1) cfg->len = 1;
	if (cfg->len > CTIL_ST_MAXLEN) cfg->len = CTIL_ST_MAXLEN;
	if (cfg->nchains < 1u) cfg->nchains = 1u;
	if (cfg->beta_q10 == 0u) cfg->beta_q10 = 1024u;

	cfg->mask = ctil_stoke_wmask(cfg->width);

	/* Core arithmetic/bitwise/shift/unary ops */
	for (i = ST_SO_ADD; i <= ST_SO_NEG; i++)
		cfg->ops[n++] = (uint8_t)i;
	if (cfg->bmi1) {
		for (i = ST_SO_ANDN; i <= ST_SO_BLSMSK; i++)
			cfg->ops[n++] = (uint8_t)i;
	}
	if (cfg->cmp_ops) {
		for (i = ST_SO_LTU; i <= ST_SO_SEL; i++)
			cfg->ops[n++] = (uint8_t)i;
	}
	cfg->nops = n;

	cfg->npool = 0;
	for (pi = 0; pi < sizeof(st_default_pool) / sizeof(st_default_pool[0]) && cfg->npool < CTIL_ST_MAXPOOL; pi++) {
		cfg->pool[cfg->npool++] = st_default_pool[pi] & cfg->mask;
	}
	for (i = 0; i < cfg->nt; i++) {
		int p;
		for (p = 0; p < cfg->np; p++)
			cfg->tin[i][p] &= cfg->mask;
		cfg->tout[i] &= cfg->mask;
	}
}

static void st_rand_opnd(const struct ctil_stoke_cfg *cfg,
                         struct ctil_stoke_opnd *o, int at, uint64_t *rng)
{
	uint32_t r = st_rng32(rng) % 20u;
	uint32_t pick = st_rng32(rng);
	o->kind = 0;
	o->ix = 0;
	o->k = 0ULL;
	if (r < 8u || (at == 0 && r < 15u)) {
		o->kind = 0;
		o->ix = (uint8_t)(pick % (uint32_t)cfg->np);
	} else if (r < 15u) {
		o->kind = 1;
		o->ix = (uint8_t)(pick % (uint32_t)at);
	} else {
		o->kind = 2;
		o->k = cfg->pool[pick % (uint32_t)cfg->npool] & cfg->mask;
	}
}

static void st_rand_op(const struct ctil_stoke_cfg *cfg,
                       struct ctil_stoke_ins *I, int at, uint64_t *rng)
{
	I->op = cfg->ops[st_rng32(rng) % (uint32_t)cfg->nops];
	if (ctil_stoke_op_arity(I->op) == 3)
		st_rand_opnd(cfg, &I->c, at, rng);
}

static void st_rand_ins(const struct ctil_stoke_cfg *cfg,
                        struct ctil_stoke_ins *I, int at, uint64_t *rng)
{
	memset(I, 0, sizeof *I);
	st_rand_op(cfg, I, at, rng);
	st_rand_opnd(cfg, &I->a, at, rng);
	st_rand_opnd(cfg, &I->b, at, rng);
}

static void st_propose(const struct ctil_stoke_cfg *cfg,
                       struct ctil_stoke_prog *p, uint64_t *rng)
{
	int i = (int)(st_rng32(rng) % (uint32_t)cfg->len);
	uint32_t r = st_rng32(rng) % 10u;
	struct ctil_stoke_ins *I = &p->in[i];

	if (r < 2u) {
		if (I->op != ST_SO_UNUSED)
			st_rand_op(cfg, I, i, rng);
	} else if (r < 5u) {
		int ar = (I->op == ST_SO_UNUSED) ? 2 : ctil_stoke_op_arity(I->op);
		if (ar == 3) {
			uint32_t which = st_rng32(rng) % 3u;
			if (which == 0u)
				st_rand_opnd(cfg, &I->a, i, rng);
			else if (which == 1u)
				st_rand_opnd(cfg, &I->b, i, rng);
			else
				st_rand_opnd(cfg, &I->c, i, rng);
		} else if (ar == 1) {
			st_rand_opnd(cfg, &I->a, i, rng);
		} else {
			if ((st_rng32(rng) & 1u) != 0u)
				st_rand_opnd(cfg, &I->a, i, rng);
			else
				st_rand_opnd(cfg, &I->b, i, rng);
		}
	} else if (r < 6u) {
		int j = (int)(st_rng32(rng) % (uint32_t)cfg->len);
		struct ctil_stoke_ins tmp = p->in[i];
		p->in[i] = p->in[j];
		p->in[j] = tmp;
		for (j = 0; j < cfg->len; j++) {
			if (p->in[j].a.kind == 1 && (int)p->in[j].a.ix >= j)
				st_rand_opnd(cfg, &p->in[j].a, j, rng);
			if (p->in[j].b.kind == 1 && (int)p->in[j].b.ix >= j)
				st_rand_opnd(cfg, &p->in[j].b, j, rng);
			if (p->in[j].c.kind == 1 && (int)p->in[j].c.ix >= j)
				st_rand_opnd(cfg, &p->in[j].c, j, rng);
		}
	} else if (r < 8u) {
		if ((st_rng32(rng) & 1u) != 0u)
			I->op = ST_SO_UNUSED;
		else
			st_rand_ins(cfg, I, i, rng);
	} else {
		struct ctil_stoke_opnd *o = (I->b.kind == 2) ? &I->b
		                          : (I->a.kind == 2) ? &I->a : NULL;
		if (o != NULL) {
			uint32_t mode = st_rng32(rng) % 5u;
			if (mode == 0u) {
				o->k += 1ULL;
			} else if (mode == 1u) {
				o->k -= 1ULL;
			} else if (mode == 2u) {
				uint32_t bit = st_rng32(rng) % (uint32_t)cfg->width;
				o->k ^= (uint64_t)1ULL << bit;
			} else if (mode == 3u) {
				o->k <<= 1;
			} else {
				o->k >>= 1;
			}
			o->k &= cfg->mask;
		}
	}
}

void ctil_stoke_run_chain_cpu(const struct ctil_stoke_cfg *cfg, uint32_t cid,
                              struct ctil_stoke_chain_out *out)
{
	struct ctil_stoke_prog cur, prop;
	uint64_t rng = cfg->seed ^ ((uint64_t)(cid + 1u) * 0x9e3779b97f4a7c15ULL);
	uint32_t ccur, dist, cperf, s;
	int clive, i;

	if (rng == 0ULL)
		rng = 0x2545F4914F6CDD1DULL;

	memset(out, 0, sizeof *out);
	memset(&cur, 0, sizeof cur);

	if (cfg->has_start && cid == 0u) {
		cur = cfg->start_prog;
	} else {
		for (i = 0; i < cfg->len; i++) {
			if ((st_rng32(&rng) & 1u) != 0u)
				st_rand_ins(cfg, &cur.in[i], i, &rng);
		}
	}

	ccur = ctil_stoke_cost(cfg, &cur, &dist, &cperf, &clive);
	if (dist == 0u) {
		out->found = 1u;
		out->best_perf = cperf;
		out->live_n = (uint32_t)clive;
		out->best_prog = cur;
		out->zeros = 1u;
	}

	for (s = 0u; s < cfg->steps; s++) {
		uint32_t cprop, nd, nperf;
		int nlive, accept;

		prop = cur;
		st_propose(cfg, &prop, &rng);
		out->proposals++;
		cprop = ctil_stoke_cost(cfg, &prop, &nd, &nperf, &nlive);

		if (cprop <= ccur) {
			accept = 1;
		} else {
			uint32_t diff = cprop - ccur;
			uint32_t d_q16 = (diff > 0xFFFFu) ? 0xFFFFFFFFu : (diff * cfg->beta_q10);
			uint32_t thresh = ctil_stoke_exp_neg_u32(d_q16);
			uint32_t u = st_rng32(&rng);
			accept = (u < thresh) ? 1 : 0;
		}

		if (accept) {
			out->accepted++;
			cur = prop;
			ccur = cprop;
			if (nd == 0u) {
				out->zeros++;
				if (!out->found || nperf < out->best_perf ||
				    (nperf == out->best_perf && (uint32_t)nlive < out->live_n)) {
					out->found = 1u;
					out->best_perf = nperf;
					out->live_n = (uint32_t)nlive;
					out->best_prog = cur;
				}
			}
		}
	}
}

static uint64_t st_live_hash(const struct ctil_stoke_ins *in, int n)
{
	uint64_t h = 0x9e3779b97f4a7c15ULL;
	int i;
	h = (h ^ (uint64_t)n) * 0xff51afd7ed558ccdULL;
	for (i = 0; i < n; i++) {
		uint64_t w0 = (uint64_t)in[i].op
		            | ((uint64_t)in[i].a.kind << 8)
		            | ((uint64_t)in[i].a.ix << 16)
		            | ((uint64_t)in[i].b.kind << 24)
		            | ((uint64_t)in[i].b.ix << 32)
		            | ((uint64_t)in[i].c.kind << 40)
		            | ((uint64_t)in[i].c.ix << 48);
		h = (h ^ w0) * 0xff51afd7ed558ccdULL;
		h ^= h >> 32;
		h = (h ^ in[i].a.k) * 0xff51afd7ed558ccdULL;
		h ^= h >> 32;
		h = (h ^ in[i].b.k) * 0xff51afd7ed558ccdULL;
		h ^= h >> 32;
		h = (h ^ in[i].c.k) * 0xff51afd7ed558ccdULL;
		h ^= h >> 32;
	}
	return h;
}

static int st_live_equal(const struct ctil_stoke_ins *a, int na,
                         const struct ctil_stoke_ins *b, int nb)
{
	int i;
	if (na != nb)
		return 0;
	for (i = 0; i < na; i++) {
		if (a[i].op != b[i].op ||
		    a[i].a.kind != b[i].a.kind || a[i].a.ix != b[i].a.ix || a[i].a.k != b[i].a.k ||
		    a[i].b.kind != b[i].b.kind || a[i].b.ix != b[i].b.ix || a[i].b.k != b[i].b.k ||
		    a[i].c.kind != b[i].c.kind || a[i].c.ix != b[i].c.ix || a[i].c.k != b[i].c.k)
			return 0;
	}
	return 1;
}

void ctil_stoke_collect_hits(const struct ctil_stoke_cfg *cfg,
                             const struct ctil_stoke_chain_out *chains,
                             uint32_t nchains,
                             struct ctil_stoke_result *res)
{
	uint32_t cid;
	res->nhits = 0;
	res->proposals = 0ULL;
	res->accepted = 0ULL;
	res->zeros = 0ULL;

	for (cid = 0u; cid < nchains; cid++) {
		struct ctil_stoke_prog norm;
		uint64_t h;
		uint32_t perf = 0u;
		int n, i, dup = 0;

		res->proposals += chains[cid].proposals;
		res->accepted += chains[cid].accepted;
		res->zeros += chains[cid].zeros;
		if (!chains[cid].found)
			continue;

		memset(&norm, 0, sizeof norm);
		n = ctil_stoke_live(&chains[cid].best_prog, cfg->len, cfg->width, norm.in);
		for (i = 0; i < n; i++)
			perf += cfg->op_cost[norm.in[i].op];
		h = st_live_hash(norm.in, n);

		for (i = 0; i < res->nhits; i++) {
			if (res->hits[i].hash == h &&
			    st_live_equal(res->hits[i].live_prog.in, res->hits[i].live_n, norm.in, n)) {
				dup = 1;
				break;
			}
		}
		if (dup)
			continue;

		/* Insert sorted by (perf, live_n, hash). */
		{
			int pos = res->nhits;
			if (pos >= CTIL_ST_MAXHITS) {
				const struct ctil_stoke_hit *last = &res->hits[CTIL_ST_MAXHITS - 1];
				if (perf > last->perf ||
				    (perf == last->perf && n > last->live_n) ||
				    (perf == last->perf && n == last->live_n && h >= last->hash))
					continue;
				pos = CTIL_ST_MAXHITS - 1;
			} else {
				res->nhits++;
			}
			while (pos > 0) {
				const struct ctil_stoke_hit *prev = &res->hits[pos - 1];
				if (prev->perf < perf ||
				    (prev->perf == perf && prev->live_n < n) ||
				    (prev->perf == perf && prev->live_n == n && prev->hash <= h))
					break;
				res->hits[pos] = res->hits[pos - 1];
				pos--;
			}
			res->hits[pos].live_prog = norm;
			res->hits[pos].live_n = n;
			res->hits[pos].perf = perf;
			res->hits[pos].hash = h;
		}
	}
}

void ctil_stoke_search(struct ctil_stoke_cfg *cfg, int backend_req,
                       struct ctil_stoke_result *res)
{
	struct ctil_stoke_chain_out *chains;
	uint32_t cid;

	memset(res, 0, sizeof *res);
	ctil_stoke_cfg_prepare(cfg);

	chains = (struct ctil_stoke_chain_out *)calloc(cfg->nchains, sizeof *chains);
	if (chains == NULL) {
		res->backend_used = CTIL_STOKE_USED_CPU;
		snprintf(res->backend_note, sizeof res->backend_note, "allocation failed");
		return;
	}

	if (backend_req == CTIL_STOKE_REQ_GPU ||
	    (backend_req == CTIL_STOKE_REQ_AUTO && cfg->nchains >= 16u)) {
		char err[128];
		err[0] = '\0';
		if (ctil_stoke_vk_run(cfg, chains, err, sizeof err)) {
			char devinfo[96];
			devinfo[0] = '\0';
			ctil_stoke_vk_available(devinfo, sizeof devinfo);
			res->backend_used = CTIL_STOKE_USED_VULKAN;
			snprintf(res->backend_note, sizeof res->backend_note, "vulkan: %s",
			         devinfo[0] ? devinfo : "compute device");
			ctil_stoke_collect_hits(cfg, chains, cfg->nchains, res);
			free(chains);
			return;
		}
		res->backend_used = CTIL_STOKE_USED_CPU_FALLBACK;
		snprintf(res->backend_note, sizeof res->backend_note, "cpu fallback: %s",
		         err[0] ? err : "vulkan unavailable");
	} else {
		res->backend_used = CTIL_STOKE_USED_CPU;
		snprintf(res->backend_note, sizeof res->backend_note,
		         backend_req == CTIL_STOKE_REQ_AUTO ? "cpu (auto: nchains < 16)" : "cpu");
	}

	for (cid = 0u; cid < cfg->nchains; cid++)
		ctil_stoke_run_chain_cpu(cfg, cid, &chains[cid]);

	ctil_stoke_collect_hits(cfg, chains, cfg->nchains, res);
	free(chains);
}

/* ---- ctil Lisp primitives ------------------------------------------------- */
#ifndef CTIL_STOKE_STANDALONE

#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define A3 car(cdr(cdr(cdr(args))))
#define A4 car(cdr(cdr(cdr(cdr(args)))))
#define A5 car(cdr(cdr(cdr(cdr(cdr(args))))))
#define A6 car(cdr(cdr(cdr(cdr(cdr(cdr(args)))))))
#define A7 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args))))))))
#define A8 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args)))))))))
#define A9 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args))))))))))
#define A10 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args)))))))))))
#define A11 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args))))))))))))
#define A12 car(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(cdr(args)))))))))))))
#define DEF(name) static L name(L args, L form)

static int st_flag(L x)
{
	if (x == NIL)
		return 0;
	if (INTP(x) && iv_sign(x->u.i) == 0)
		return 0;
	return 1;
}

static uint64_t st_u64(L x, L form, const char *what)
{
	if (!INTP(x))
		ctil_error(form, "%s: expected integer", what);
	return iv_lo(x->u.i);
}

static int st_parse_op_sym(L sym)
{
	const char *s;
	int i;
	if (!SYMBOLP(sym))
		return -1;
	s = sym->u.s.name;
	if (s[0] == ':')
		s++;
	for (i = ST_SO_ADD; i < ST_SO_N; i++) {
		if (!strcmp(s, st_op_names[i]))
			return i;
	}
	return -1;
}

static int st_lower_expr_rec(L expr, struct ctil_stoke_prog *p, int *at,
                             int maxlen, int np, uint64_t mask,
                             struct ctil_stoke_opnd *out)
{
	const char *s;
	int op;
	struct ctil_stoke_ins ins;

	memset(out, 0, sizeof *out);
	if (INTP(expr)) {
		out->kind = 2;
		out->k = iv_lo(expr->u.i) & mask;
		return 1;
	}
	if (!CONSP(expr) || !SYMBOLP(CAR(expr)))
		return 0;
	s = CAR(expr)->u.s.name;
	if (s[0] == ':')
		s++;
	if (!strcmp(s, "VAR")) {
		L id = car(cdr(expr));
		int64_t v;
		if (!INTP(id))
			return 0;
		v = iv_to_i64(id->u.i);
		if (v < 0 || v >= np)
			return 0;
		out->kind = 0;
		out->ix = (uint8_t)v;
		return 1;
	}
	if (!strcmp(s, "WRAP")) {
		return st_lower_expr_rec(car(cdr(cdr(expr))), p, at, maxlen, np, mask, out);
	}
	op = st_parse_op_sym(CAR(expr));
	if (op <= 0)
		return 0;
	memset(&ins, 0, sizeof ins);
	ins.op = (uint8_t)op;
	if (!st_lower_expr_rec(car(cdr(expr)), p, at, maxlen, np, mask, &ins.a))
		return 0;
	if (ctil_stoke_op_arity((uint8_t)op) >= 2) {
		if (!st_lower_expr_rec(car(cdr(cdr(expr))), p, at, maxlen, np, mask, &ins.b))
			return 0;
	}
	if (ctil_stoke_op_arity((uint8_t)op) == 3) {
		if (!st_lower_expr_rec(car(cdr(cdr(cdr(expr)))), p, at, maxlen, np, mask, &ins.c))
			return 0;
	}
	if (*at >= maxlen)
		return 0;
	p->in[*at] = ins;
	out->kind = 1;
	out->ix = (uint8_t)(*at);
	(*at)++;
	return 1;
}

static L st_op_kw(uint8_t op)
{
	char buf[32];
	snprintf(buf, sizeof buf, ":%s", ctil_stoke_op_name(op));
	return intern(buf);
}

static L st_opnd_to_lisp(const struct ctil_stoke_opnd *o, const L *tmp_exprs, int use_seq)
{
	if (o->kind == 0)
		return list2(intern(":VAR"), mk_int64((int64_t)o->ix));
	if (o->kind == 2)
		return mk_int(iv_from_u64(o->k));
	if (use_seq)
		return list2(intern(":TMP"), mk_int64((int64_t)o->ix));
	return tmp_exprs[o->ix];
}

static L st_hit_to_lisp(const struct ctil_stoke_hit *hit)
{
	int refs[CTIL_ST_MAXLEN];
	int i, q, shared = 0;
	L tmp_exprs[CTIL_ST_MAXLEN];

	if (hit->live_n <= 0)
		return mk_int64(0);

	memset(refs, 0, sizeof refs);
	for (i = 0; i < hit->live_n; i++) {
		const struct ctil_stoke_ins *I = &hit->live_prog.in[i];
		int ar = ctil_stoke_op_arity(I->op);
		for (q = 0; q < ar; q++) {
			const struct ctil_stoke_opnd *o = (q == 0) ? &I->a : (q == 1) ? &I->b : &I->c;
			if (o->kind == 1 && (int)o->ix < i) {
				refs[o->ix]++;
				if (refs[o->ix] > 1)
					shared = 1;
			}
		}
	}

	if (!shared) {
		for (i = 0; i < hit->live_n; i++) {
			const struct ctil_stoke_ins *I = &hit->live_prog.in[i];
			int ar = ctil_stoke_op_arity(I->op);
			L kw = st_op_kw(I->op);
			if (ar == 1)
				tmp_exprs[i] = list2(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 0));
			else if (ar == 2)
				tmp_exprs[i] = list3(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 0),
				                     st_opnd_to_lisp(&I->b, tmp_exprs, 0));
			else
				tmp_exprs[i] = list4(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 0),
				                     st_opnd_to_lisp(&I->b, tmp_exprs, 0),
				                     st_opnd_to_lisp(&I->c, tmp_exprs, 0));
		}
		return tmp_exprs[hit->live_n - 1];
	}

	/* Shared DAG: emit (:SEQ ((0 e0) (1 e1) ...) (:TMP last)) */
	{
		L binds = NIL;
		for (i = 0; i < hit->live_n; i++) {
			const struct ctil_stoke_ins *I = &hit->live_prog.in[i];
			int ar = ctil_stoke_op_arity(I->op);
			L kw = st_op_kw(I->op);
			L e;
			if (ar == 1)
				e = list2(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 1));
			else if (ar == 2)
				e = list3(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 1),
				          st_opnd_to_lisp(&I->b, tmp_exprs, 1));
			else
				e = list4(kw, st_opnd_to_lisp(&I->a, tmp_exprs, 1),
				          st_opnd_to_lisp(&I->b, tmp_exprs, 1),
				          st_opnd_to_lisp(&I->c, tmp_exprs, 1));
			binds = cons(list2(mk_int64((int64_t)i), e), binds);
		}
		return list3(intern(":SEQ"), nreverse(binds),
		             list2(intern(":TMP"), mk_int64((int64_t)(hit->live_n - 1))));
	}
}

/* (%stoke-gpu-info) -> (available-p . info-string) */
DEF(p_stoke_gpu_info)
{
	char info[128];
	int ok;
	(void)args;
	(void)form;
	info[0] = '\0';
	ok = ctil_stoke_vk_available(info, sizeof info);
	return cons(BOOL(ok), mk_str(info, strlen(info)));
}

/* (%stoke-search width np tests start-expr len steps nchains beta seed bmi1 cmp-ops op-costs backend)
 *   tests: list of ((in0 in1 ...) . out)
 *   beta: integer or float (inverse temperature, default 1.0)
 *   op-costs: NIL or alist ((:op . cost-num) ...) where 1.0 = 64 ticks
 *   backend: :CPU, :GPU, or :AUTO (NIL -> :CPU)
 * -> (hits proposals accepted zeros backend-kw backend-note)
 *   where each hit is (expr cost-ticks live-n) */
DEF(p_stoke_search)
{
	struct ctil_stoke_cfg cfg;
	struct ctil_stoke_result res;
	int width = (int)st_u64(A0, form, "%stoke-search width");
	int np = (int)st_u64(A1, form, "%stoke-search np");
	L tests = A2;
	L start_expr = A3;
	int len = (int)st_u64(A4, form, "%stoke-search len");
	uint32_t steps = (uint32_t)st_u64(A5, form, "%stoke-search steps");
	uint32_t nchains = (uint32_t)st_u64(A6, form, "%stoke-search nchains");
	L beta_arg = A7;
	uint64_t seed = st_u64(A8, form, "%stoke-search seed");
	int bmi1 = st_flag(A9);
	int cmp_ops = st_flag(A10);
	L op_costs = A11;
	L backend_arg = A12;
	int backend_req = CTIL_STOKE_REQ_CPU;
	L cur, hits_l = NIL, bkw;
	int i;

	ctil_stoke_cfg_defaults(&cfg, width, np);
	cfg.len = len;
	cfg.steps = steps;
	cfg.nchains = nchains;
	cfg.seed = seed;
	cfg.bmi1 = bmi1;
	cfg.cmp_ops = cmp_ops;

	if (beta_arg != NIL) {
		double b = 1.0;
		if (INTP(beta_arg))
			b = iv_to_double(beta_arg->u.i);
		else if (beta_arg->kind == K_FLT)
			b = beta_arg->u.f.v;
		if (b <= 0.0)
			b = 1.0;
		cfg.beta_q10 = (uint32_t)(b * 1024.0 + 0.5);
		if (cfg.beta_q10 == 0u)
			cfg.beta_q10 = 1u;
	}

	if (op_costs != NIL) {
		for (cur = op_costs; CONSP(cur); cur = CDR(cur)) {
			L entry = CAR(cur);
			int op;
			double cv = 1.0;
			if (!CONSP(entry))
				continue;
			op = st_parse_op_sym(CAR(entry));
			if (op <= 0 || op >= ST_SO_N)
				continue;
			if (INTP(CDR(entry)))
				cv = iv_to_double(CDR(entry)->u.i);
			else if (CDR(entry)->kind == K_FLT)
				cv = CDR(entry)->u.f.v;
			if (cv < 0.0)
				cv = 0.0;
			cfg.op_cost[op] = (uint32_t)(cv * (double)CTIL_ST_COST_UNIT + 0.5);
		}
	}

	if (backend_arg != NIL && SYMBOLP(backend_arg)) {
		const char *bn = backend_arg->u.s.name;
		if (bn[0] == ':')
			bn++;
		if (!strcmp(bn, "GPU") || !strcmp(bn, "VULKAN"))
			backend_req = CTIL_STOKE_REQ_GPU;
		else if (!strcmp(bn, "AUTO"))
			backend_req = CTIL_STOKE_REQ_AUTO;
		else
			backend_req = CTIL_STOKE_REQ_CPU;
	}

	cfg.nt = 0;
	for (cur = tests; CONSP(cur) && cfg.nt < CTIL_ST_MAXT; cur = CDR(cur)) {
		L pair = CAR(cur);
		L ins = car(pair);
		L outv = cdr(pair);
		int p;
		for (p = 0; p < cfg.np; p++) {
			if (!CONSP(ins))
				ctil_error(form, "%%stoke-search: test input shorter than np");
			cfg.tin[cfg.nt][p] = st_u64(CAR(ins), form, "%stoke-search test input");
			ins = CDR(ins);
		}
		cfg.tout[cfg.nt] = st_u64(outv, form, "%stoke-search test output");
		cfg.nt++;
	}

	if (start_expr != NIL) {
		int at = 0;
		struct ctil_stoke_opnd root_opnd;
		struct ctil_stoke_prog sp;
		memset(&sp, 0, sizeof sp);
		if (st_lower_expr_rec(start_expr, &sp, &at, cfg.len, cfg.np,
		                      ctil_stoke_wmask(cfg.width), &root_opnd)) {
			if (at == 0 && root_opnd.kind != 1) {
				/* Bare var or const: materialize as OR x, x (or ADD x, 0) */
				sp.in[0].op = ST_SO_OR;
				sp.in[0].a = root_opnd;
				sp.in[0].b = root_opnd;
				at = 1;
			}
			if (at > 0) {
				cfg.has_start = 1;
				cfg.start_prog = sp;
			}
		}
	}

	ctil_stoke_search(&cfg, backend_req, &res);

	for (i = res.nhits - 1; i >= 0; i--) {
		L ex = st_hit_to_lisp(&res.hits[i]);
		L entry = list3(ex,
		                mk_int64((int64_t)res.hits[i].perf),
		                mk_int64((int64_t)res.hits[i].live_n));
		hits_l = cons(entry, hits_l);
	}

	if (res.backend_used == CTIL_STOKE_USED_VULKAN)
		bkw = intern(":VULKAN");
	else if (res.backend_used == CTIL_STOKE_USED_CPU_FALLBACK)
		bkw = intern(":CPU-FALLBACK");
	else
		bkw = intern(":CPU");

	return cons(hits_l,
	       cons(mk_int(iv_from_u64(res.proposals)),
	       cons(mk_int(iv_from_u64(res.accepted)),
	       cons(mk_int(iv_from_u64(res.zeros)),
	       cons(bkw,
	       cons(mk_str(res.backend_note, strlen(res.backend_note)), NIL))))));
}

void stoke_init(void)
{
	defprim("%STOKE-GPU-INFO", p_stoke_gpu_info, 0, 0);
	defprim("%STOKE-SEARCH", p_stoke_search, 13, 13);
}

#endif
