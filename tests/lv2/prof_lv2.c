/* prof_lv2.c - end-to-end LV2 sampling profiler test (--profile 1, tools/ctil/resolute/lv2/lv2.c):
 * touches guest RAM in a loop through non-inlined helpers so the 2 ms sampler collects real page-fault PC and PPC64
 * backchain samples while preserving 100% of guest RAM data across unmap/remap recovery.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "lv2sc.h"

static __attribute__((noinline)) uint32_t touch_ram_leaf(uint32_t off, uint32_t iter)
{
	uint32_t v = CTIL_N(host_mem_read32)(off);
	uint32_t next = v + 1u + (iter & 3u);
	CTIL_N(host_mem_write32)(off, next);
	return next;
}

static __attribute__((noinline)) uint32_t touch_ram_loop(uint32_t off, uint32_t rounds)
{
	uint32_t i, acc = 0;
	for (i = 0; i < rounds; i++)
		acc ^= touch_ram_leaf(off, i);
	return acc;
}

void CTIL_N(main)(void)
{
	uint64_t start = lv2_usec();
	uint32_t expected = 0x12345678u;
	uint32_t iter = 0;
	CTIL_N(host_mem_write32)(0x1000u, expected);
	/* Spin touching guest RAM for ~40 ms so --profile 1 (2000 us) captures multiple samples and recovers cleanly */
	while (lv2_usec() - start < 40000ull) {
		uint32_t got = touch_ram_loop(0x1000u, 64u);
		(void)got;
		iter++;
		lv2_heartbeat();
	}
	/* Verify exact arithmetic preservation of guest RAM across all unmap/remap cycles:
	 * each call to touch_ram_loop(64) adds sum_{i=0..63} (1 + (i & 3)) = 64 + 16*(0+1+2+3) = 160 */
	CHECK(CTIL_N(host_mem_read32)(0x1000u) == expected + iter * 160u, CTIL_N(host_mem_read32)(0x1000u));
	check_end("prof_lv2");
}
