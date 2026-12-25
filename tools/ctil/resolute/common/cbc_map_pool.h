/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Coalescing 64 KiB-aligned free-span allocator for CBC_MAP_ROOM reservations
 * shared by linux_rt.c, unix.c, and win32.c. Callers hold their own lock. */
#ifndef CTIL_CBC_MAP_POOL_H
#define CTIL_CBC_MAP_POOL_H

#include <stdint.h>

#define CBC_MAP_ALIGN    ((uint64_t)0x10000u)
#define CBC_MAP_FREE_MAX 4096u

struct cbc_map_span {
	uint64_t addr;
	uint64_t len;
};

struct cbc_map_pool {
	uint64_t base;
	uint64_t next;
	uint64_t room;
	uint32_t nfree;
	struct cbc_map_span free[CBC_MAP_FREE_MAX];
};

static inline uint64_t cbc_map_round(uint64_t n)
{
	if (n == 0 || n > UINT64_MAX - (CBC_MAP_ALIGN - 1u))
		return 0;
	return (n + (CBC_MAP_ALIGN - 1u)) & ~(CBC_MAP_ALIGN - 1u);
}

/* Locate a best-fit free span >= size (sets *out_idx = index), or the bump
 * frontier (sets *out_idx = UINT32_MAX). Returns 0 when out of address room. */
static inline uint64_t cbc_map_pool_find(const struct cbc_map_pool *p, uint64_t size, uint32_t *out_idx)
{
	uint32_t i, best = UINT32_MAX;
	uint64_t best_len = UINT64_MAX;

	for (i = 0; i < p->nfree; i++) {
		uint64_t len = p->free[i].len;
		if (len >= size && len < best_len) {
			best = i;
			best_len = len;
			if (len == size)
				break;
		}
	}
	if (best != UINT32_MAX) {
		*out_idx = best;
		return p->free[best].addr;
	}
	if (size <= p->base + p->room - p->next) {
		*out_idx = UINT32_MAX;
		return p->next;
	}
	return 0;
}

/* Commit an allocation previously located by cbc_map_pool_find. */
static inline void cbc_map_pool_take(struct cbc_map_pool *p, uint64_t size, uint32_t idx)
{
	uint32_t i;

	if (idx == UINT32_MAX) {
		p->next += size;
		return;
	}
	if (p->free[idx].len == size) {
		p->nfree--;
		for (i = idx; i < p->nfree; i++)
			p->free[i] = p->free[i + 1u];
	} else {
		p->free[idx].addr += size;
		p->free[idx].len -= size;
	}
}

/* Validate [addr, addr + size) against [base, next) and existing free spans.
 * Returns 1 and writes sorted insertion index to *out_pos when valid; 0 else. */
static inline int cbc_map_pool_check_free(const struct cbc_map_pool *p, uint64_t addr, uint64_t size,
					  uint32_t *out_pos)
{
	uint32_t lo = 0, hi = p->nfree;

	if (p->base == 0 || size == 0 || (addr & (CBC_MAP_ALIGN - 1u)) != 0 || (size & (CBC_MAP_ALIGN - 1u)) != 0)
		return 0;
	if (addr < p->base || addr >= p->next || size > p->next - addr)
		return 0;
	while (lo < hi) {
		uint32_t mid = lo + ((hi - lo) >> 1);
		if (p->free[mid].addr < addr)
			lo = mid + 1u;
		else
			hi = mid;
	}
	if (lo > 0 && p->free[lo - 1u].addr + p->free[lo - 1u].len > addr)
		return 0;
	if (lo < p->nfree && addr + size > p->free[lo].addr)
		return 0;
	*out_pos = lo;
	return 1;
}

/* Insert validated [addr, addr + size) at sorted index pos, coalescing with
 * adjacent free spans and rewinding p->next whenever the tail touches it. */
static inline void cbc_map_pool_insert_free(struct cbc_map_pool *p, uint64_t addr, uint64_t size, uint32_t pos)
{
	int merge_prev = (pos > 0 && p->free[pos - 1u].addr + p->free[pos - 1u].len == addr);
	int merge_next = (pos < p->nfree && addr + size == p->free[pos].addr);
	uint32_t i;

	if (merge_prev && merge_next) {
		p->free[pos - 1u].len += size + p->free[pos].len;
		p->nfree--;
		for (i = pos; i < p->nfree; i++)
			p->free[i] = p->free[i + 1u];
	} else if (merge_prev) {
		p->free[pos - 1u].len += size;
	} else if (merge_next) {
		p->free[pos].addr = addr;
		p->free[pos].len += size;
	} else if (addr + size == p->next) {
		p->next = addr;
		return;
	} else if (p->nfree < CBC_MAP_FREE_MAX) {
		for (i = p->nfree; i > pos; i--)
			p->free[i] = p->free[i - 1u];
		p->free[pos].addr = addr;
		p->free[pos].len = size;
		p->nfree++;
	} else {
		uint32_t sm = 0;
		for (i = 1u; i < p->nfree; i++)
			if (p->free[i].len < p->free[sm].len)
				sm = i;
		if (size > p->free[sm].len) {
			p->nfree--;
			for (i = sm; i < p->nfree; i++)
				p->free[i] = p->free[i + 1u];
			if (sm < pos)
				pos--;
			for (i = p->nfree; i > pos; i--)
				p->free[i] = p->free[i - 1u];
			p->free[pos].addr = addr;
			p->free[pos].len = size;
			p->nfree++;
		}
	}
	if (p->nfree > 0 && p->free[p->nfree - 1u].addr + p->free[p->nfree - 1u].len == p->next)
		p->next = p->free[--p->nfree].addr;
}

#endif /* CTIL_CBC_MAP_POOL_H */
