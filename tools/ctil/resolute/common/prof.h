/* prof.h - bounded sampling profiler for freestanding hosts (LV2): open-addressed PC/caller histograms,
 * closed-sum top-N reporting, codecache region accounting, safe PPC64 ELFv2 backchain walk, and cadence telemetry.
 * Pure C99, zero heap allocation, no clock/thread/OS calls inside this header.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#ifndef CTIL_PROF_H
#define CTIL_PROF_H

#include <stdint.h>
#include <string.h>

enum {
	PROF_TABLE_BITS = 12u,
	PROF_TABLE_SIZE = 1u << PROF_TABLE_BITS, /* 4096 open-addressed slots */
	PROF_TABLE_MASK = PROF_TABLE_SIZE - 1u,
	PROF_TOP_N = 32u,
	PROF_MAX_CHAIN = 16u,
	PROF_MAX_FRAME_BYTES = 65536u,
	PROF_DEFAULT_PERIOD_US = 2000u,
	PROF_MIN_PERIOD_US = 100u,
	PROF_MAX_PERIOD_US = 1000000u
};

#define PROF_KEY_ZERO_SENTINEL UINT64_C(0xFFFFFFFFFFFFFFFF)

struct prof_entry {
	uint64_t key; /* 0 = empty slot; sampled PC or caller LR */
	uint32_t count;
};

struct prof_hist {
	struct prof_entry slot[PROF_TABLE_SIZE];
	uint32_t used;
	uint32_t total;    /* total increments (includes overflow so sums always close) */
	uint32_t overflow; /* samples whose key could not be inserted into a full table */
};

struct lv2_prof {
	struct prof_hist self_pc;
	struct prof_hist caller_pc;
	uint64_t code_lo, code_hi;   /* executable host .text range [code_lo, code_hi) */
	uint64_t cc_lo, cc_hi;       /* JIT .codecache range [cc_lo, cc_hi) */
	uint64_t cc_blocks_end;      /* cc_lo + block region bytes; [cc_blocks_end, cc_hi) = stubs */
	uint64_t stack_lo, stack_hi; /* main PPU thread stack bounds [stack_lo, stack_hi) */
	uint64_t start_us, end_us;
	uint32_t period_us;
	uint32_t samples;         /* total PC samples captured */
	uint32_t host_samples;    /* samples outside [cc_lo, cc_hi) */
	uint32_t cc_samples;      /* samples inside [cc_lo, cc_hi) */
	uint32_t cc_stub_samples; /* samples inside [cc_blocks_end, cc_hi) */
	uint32_t non_gmem_ticks;  /* ticks where main did not touch guest RAM */
	uint32_t no_chain;        /* samples whose backchain yielded no valid caller LR */
	uint32_t chain_frames;    /* total valid stack frames walked across all samples */
	uint32_t ctx_errors;      /* context read failures */
};

typedef uint64_t (*prof_read_u64_fn)(void *ctx, uint64_t addr);

static inline void prof_init(struct lv2_prof *p, uint32_t period_us, uint64_t code_lo, uint64_t code_hi,
			     uint64_t cc_lo, uint64_t cc_hi, uint64_t cc_blocks_end, uint64_t stack_lo,
			     uint64_t stack_hi, uint64_t now_us)
{
	memset(p, 0, sizeof *p);
	p->period_us = period_us;
	p->code_lo = code_lo;
	p->code_hi = code_hi;
	p->cc_lo = cc_lo;
	p->cc_hi = cc_hi;
	p->cc_blocks_end = cc_blocks_end;
	p->stack_lo = stack_lo;
	p->stack_hi = stack_hi;
	p->start_us = now_us;
	p->end_us = now_us;
}

/* Open-addressed histogram increment; returns 1 if stored in table, 0 if overflowed (still counted in total). */
static inline int prof_hist_add(struct prof_hist *h, uint64_t key)
{
	uint32_t idx, step;
	if (key == 0)
		key = PROF_KEY_ZERO_SENTINEL;
	h->total++;
	idx = (uint32_t)(((key >> 2) * UINT64_C(2654435761)) & PROF_TABLE_MASK);
	for (step = 0; step < PROF_TABLE_SIZE; step++) {
		struct prof_entry *e = &h->slot[(idx + step) & PROF_TABLE_MASK];
		if (e->key == key) {
			e->count++;
			return 1;
		}
		if (e->key == 0) {
			e->key = key;
			e->count = 1;
			h->used++;
			return 1;
		}
	}
	h->overflow++;
	return 0;
}

static inline int prof_in_cc(const struct lv2_prof *p, uint64_t pc)
{
	return p->cc_hi > p->cc_lo && pc >= p->cc_lo && pc < p->cc_hi;
}

static inline int prof_valid_code_pc(const struct lv2_prof *p, uint64_t pc)
{
	if (pc == 0 || (pc & 3u) != 0)
		return 0;
	if (p->code_hi > p->code_lo && pc >= p->code_lo && pc < p->code_hi)
		return 1;
	return prof_in_cc(p, pc);
}

/* Safe PPC64 ELFv2 backchain walk: r1 -> [sp+0] = next_sp, caller LR at [next_sp+16].
 * Every frame pointer is strictly validated against alignment, monotonic growth, max frame size, and [stack_lo, stack_hi).
 * Records the first valid caller LR into caller_pc, or increments no_chain if none can be validated safely. */
static inline uint32_t prof_walk_ppc64(struct lv2_prof *p, uint64_t sp, prof_read_u64_fn read_u64, void *ctx)
{
	uint32_t depth = 0;
	uint64_t cur = sp;
	if (!read_u64 || p->stack_hi <= p->stack_lo) {
		p->no_chain++;
		return 0;
	}
	for (depth = 0; depth < PROF_MAX_CHAIN; depth++) {
		uint64_t next_sp, lr;
		if (cur == 0 || (cur & 15u) != 0 || cur < p->stack_lo || cur + 8u > p->stack_hi)
			break;
		next_sp = read_u64(ctx, cur);
		if (next_sp <= cur || (next_sp & 15u) != 0 || next_sp - cur > PROF_MAX_FRAME_BYTES)
			break;
		if (next_sp < p->stack_lo || next_sp + 24u > p->stack_hi)
			break;
		lr = read_u64(ctx, next_sp + 16u);
		if (!prof_valid_code_pc(p, lr))
			break;
		if (depth == 0)
			prof_hist_add(&p->caller_pc, lr);
		p->chain_frames++;
		cur = next_sp;
	}
	if (depth == 0)
		p->no_chain++;
	return depth;
}

static inline void prof_record(struct lv2_prof *p, uint64_t pc, uint64_t sp, prof_read_u64_fn read_u64, void *ctx)
{
	p->samples++;
	if (prof_in_cc(p, pc)) {
		p->cc_samples++;
		if (p->cc_blocks_end > p->cc_lo && pc >= p->cc_blocks_end)
			p->cc_stub_samples++;
	} else {
		p->host_samples++;
	}
	prof_hist_add(&p->self_pc, pc);
	prof_walk_ppc64(p, sp, read_u64, ctx);
}

/* Extract up to MAX_N highest-count entries (descending count, tie-break ascending key).
 * Writes the exact closed-sum remainder (all entries outside top + overflow) to *OUT_OUTSIDE. */
static inline uint32_t prof_top(const struct prof_hist *h, struct prof_entry *out, uint32_t max_n,
				uint32_t *out_outside)
{
	uint32_t n = 0, i, j, top_sum = 0;
	for (i = 0; i < PROF_TABLE_SIZE; i++) {
		const struct prof_entry *e = &h->slot[i];
		if (e->key == 0 || e->count == 0)
			continue;
		if (n < max_n) {
			j = n++;
		} else if (e->count > out[max_n - 1u].count ||
			   (e->count == out[max_n - 1u].count && e->key < out[max_n - 1u].key)) {
			j = max_n - 1u;
		} else {
			continue;
		}
		out[j] = *e;
		while (j > 0 && (out[j].count > out[j - 1u].count ||
				 (out[j].count == out[j - 1u].count && out[j].key < out[j - 1u].key))) {
			struct prof_entry tmp = out[j - 1u];
			out[j - 1u] = out[j];
			out[j] = tmp;
			j--;
		}
	}
	for (i = 0; i < n; i++)
		top_sum += out[i].count;
	if (out_outside)
		*out_outside = h->total >= top_sum ? h->total - top_sum : 0;
	return n;
}

static inline void prof_cadence(const struct lv2_prof *p, uint64_t *elapsed_us, uint64_t *us_per_sample,
				uint64_t *us_per_tick)
{
	uint64_t el = p->end_us > p->start_us ? p->end_us - p->start_us : 0;
	uint64_t ticks = (uint64_t)p->samples + (uint64_t)p->non_gmem_ticks;
	if (elapsed_us)
		*elapsed_us = el;
	if (us_per_sample)
		*us_per_sample = p->samples ? el / p->samples : 0;
	if (us_per_tick)
		*us_per_tick = ticks ? el / ticks : 0;
}

/* Rounded tenths of a percent (e.g. 423 -> 42.3%), zero FP needed. */
static inline uint32_t prof_pct_tenths(uint32_t count, uint32_t total)
{
	if (total == 0)
		return 0;
	return (uint32_t)(((uint64_t)count * 1000u + (uint64_t)(total / 2u)) / (uint64_t)total);
}

#endif
