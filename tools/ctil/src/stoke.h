/* stoke.h - STOKE-style MCMC superoptimizer (port of ucas src/stoch.c)
 * with bit-exact CPU reference and Vulkan GPU-parallel chain execution.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compile with -DCTIL_STOKE_STANDALONE to link without the ctil Lisp runtime
 * (used by tests/ctil/stoke_test.c and tests/ctil/stoke_gpu_test.c).
 */
#ifndef CTIL_STOKE_H
#define CTIL_STOKE_H

#include <stddef.h>
#include <stdint.h>

#define CTIL_ST_MAXLEN   12
#define CTIL_ST_MAXP     4
#define CTIL_ST_MAXT     64
#define CTIL_ST_MAXHITS  16
#define CTIL_ST_MAXPOOL  24
#define CTIL_ST_COST_UNIT 64u   /* 1.0 cost unit = 64 fixed-point ticks */

enum ctil_stoke_op {
	ST_SO_UNUSED = 0,
	ST_SO_ADD,      /* a + b */
	ST_SO_SUB,      /* a - b */
	ST_SO_MUL,      /* a * b */
	ST_SO_AND,      /* a & b */
	ST_SO_OR,       /* a | b */
	ST_SO_XOR,      /* a ^ b */
	ST_SO_SHL,      /* a << b (bad if b >= width) */
	ST_SO_SHR,      /* logical a >> b (bad if b >= width) */
	ST_SO_SAR,      /* arithmetic a >> b (bad if b >= width) */
	ST_SO_NOT,      /* ~a */
	ST_SO_NEG,      /* -a */
	ST_SO_ANDN,     /* ~a & b (BMI1) */
	ST_SO_BLSR,     /* a & (a - 1) (BMI1) */
	ST_SO_BLSI,     /* a & -a (BMI1) */
	ST_SO_BLSMSK,   /* a ^ (a - 1) (BMI1) */
	ST_SO_LTU,      /* (a < b) unsigned ? 1 : 0 */
	ST_SO_LTS,      /* (a < b) signed ? 1 : 0 */
	ST_SO_EQ,       /* (a == b) ? 1 : 0 */
	ST_SO_SEL,      /* a != 0 ? b : c */
	ST_SO_N
};

enum ctil_stoke_backend_req {
	CTIL_STOKE_REQ_CPU  = 0,
	CTIL_STOKE_REQ_GPU  = 1,
	CTIL_STOKE_REQ_AUTO = 2
};

enum ctil_stoke_backend_used {
	CTIL_STOKE_USED_CPU          = 0,
	CTIL_STOKE_USED_VULKAN       = 1,
	CTIL_STOKE_USED_CPU_FALLBACK = 2
};

struct ctil_stoke_opnd {
	uint8_t kind;   /* 0 = input param, 1 = earlier temp, 2 = constant */
	uint8_t ix;
	uint64_t k;
};

struct ctil_stoke_ins {
	uint8_t op;
	struct ctil_stoke_opnd a, b, c;
};

struct ctil_stoke_prog {
	struct ctil_stoke_ins in[CTIL_ST_MAXLEN];
};

struct ctil_stoke_cfg {
	int width;          /* 1..64 */
	int np;             /* 1..CTIL_ST_MAXP */
	int nt;             /* 1..CTIL_ST_MAXT */
	int len;            /* 1..CTIL_ST_MAXLEN */
	uint32_t steps;     /* MCMC proposals per chain */
	uint32_t nchains;   /* independent parallel chains */
	uint32_t beta_q10;  /* inverse temperature * 1024 (default 1024 = 1.0) */
	uint64_t seed;
	int bmi1;           /* 1 = include ANDN/BLSR/BLSI/BLSMSK */
	int cmp_ops;        /* 1 = include LTU/LTS/EQ/SEL */
	int has_start;      /* 1 = start_prog seeds even-numbered chains */
	struct ctil_stoke_prog start_prog;

	uint32_t op_cost[ST_SO_N];  /* per-op cost in CTIL_ST_COST_UNIT (1/64) ticks */
	uint64_t tin[CTIL_ST_MAXT][CTIL_ST_MAXP];
	uint64_t tout[CTIL_ST_MAXT];

	/* populated by ctil_stoke_prepare_cfg */
	uint64_t mask;
	int nops;
	uint8_t ops[ST_SO_N];
	int npool;
	uint64_t pool[CTIL_ST_MAXPOOL];
};

struct ctil_stoke_chain_out {
	uint32_t found;
	uint32_t best_perf;
	uint32_t proposals;
	uint32_t accepted;
	uint32_t zeros;
	uint32_t live_n;
	struct ctil_stoke_prog best_prog;
};

struct ctil_stoke_hit {
	struct ctil_stoke_prog live_prog;
	int live_n;
	uint32_t perf;      /* in CTIL_ST_COST_UNIT (1/64) ticks */
	uint64_t hash;
};

struct ctil_stoke_result {
	struct ctil_stoke_hit hits[CTIL_ST_MAXHITS];
	int nhits;
	uint64_t proposals;
	uint64_t accepted;
	uint64_t zeros;
	int backend_used;   /* enum ctil_stoke_backend_used */
	char backend_note[128];
};

/* Core helpers shared by CPU, Vulkan backend, and tests. */
uint64_t ctil_stoke_wmask(int width);
int64_t ctil_stoke_sext(uint64_t v, int width);
int ctil_stoke_op_arity(uint8_t op);
const char *ctil_stoke_op_name(uint8_t op);

/* Bit-exact PRNG and Metropolis acceptance shared between CPU and GLSL GPU. */
uint64_t ctil_stoke_xorshift64s(uint64_t *st);
uint32_t ctil_stoke_exp_neg_u32(uint32_t d_q16);

/* Program evaluation, liveness/renumbering, cost, and packing. */
uint64_t ctil_stoke_run(const struct ctil_stoke_prog *p, int len, int width,
                        const uint64_t *in, int *bad);
int ctil_stoke_live(const struct ctil_stoke_prog *p, int len, int width,
                    struct ctil_stoke_ins *out);
uint32_t ctil_stoke_perf(const struct ctil_stoke_prog *p, int len, int width,
                         const uint32_t *op_cost, int *live_n_out);
uint32_t ctil_stoke_cost(const struct ctil_stoke_cfg *cfg,
                         const struct ctil_stoke_prog *p,
                         uint32_t *dist_out, uint32_t *perf_out, int *live_n_out);

void ctil_stoke_pack_prog(const struct ctil_stoke_prog *p, uint32_t out[CTIL_ST_MAXLEN * 8]);
void ctil_stoke_unpack_prog(const uint32_t in[CTIL_ST_MAXLEN * 8], struct ctil_stoke_prog *p);

/* Initialize defaults and populate ops[] / pool[] / mask. */
void ctil_stoke_cfg_defaults(struct ctil_stoke_cfg *cfg, int width, int np);
void ctil_stoke_cfg_prepare(struct ctil_stoke_cfg *cfg);

/* Run one chain on CPU (used directly and as bit-exact reference for GPU). */
void ctil_stoke_run_chain_cpu(const struct ctil_stoke_cfg *cfg, uint32_t cid,
                              struct ctil_stoke_chain_out *out);

/* Deduplicate and sort per-chain winners into result. */
void ctil_stoke_collect_hits(const struct ctil_stoke_cfg *cfg,
                             const struct ctil_stoke_chain_out *chains,
                             uint32_t nchains,
                             struct ctil_stoke_result *res);

/* Full search entry point (CPU, GPU, or AUTO; never silent fallback). */
void ctil_stoke_search(struct ctil_stoke_cfg *cfg, int backend_req,
                       struct ctil_stoke_result *res);

/* Vulkan GPU backend hooks (implemented in stoke_vk.c). */
int ctil_stoke_vk_available(char *info, size_t info_cap);
int ctil_stoke_vk_run(const struct ctil_stoke_cfg *cfg,
                      struct ctil_stoke_chain_out *chains,
                      char *err, size_t err_cap);

#ifndef CTIL_STOKE_STANDALONE
void stoke_init(void);
#endif

#endif
