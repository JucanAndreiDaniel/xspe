/* still.c - a run that stands still ends by itself (--hang-guard, tools/ctil/resolute/lv2/lv2.c), one that works on does
 * not. HOW is the way it stands, or does not (tests.cmake has what each must say):
 *   1  the main thread goes round and reads guest memory: its place is said
 *   2  it waits for ever on a condition that nobody signals
 *   3  it waits for an SPU thread that never ends
 *   4  as 2, while another thread goes on and beats: that is no sign of life of the run's
 *   5  as 2, and the teardown does not end either: the last way out
 *   6  slow, but it gets on: a sign of life every 700 ms where the limit is a second
 *   7  it stands for three seconds and the guard is off, or its limit longer
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "lv2sc.h"
#if HOW == 3
#include "stillcode.h"
#endif

#if HOW == 2 || HOW == 4 || HOW == 5
static void wait_for_ever(void)
{
	uint32_t m, c;
	CHECK(lv2_mutex_make(&m, "never") == 0, 0);
	CHECK(lv2_cond_make(&c, m, "never") == 0, 0);
	lv2_mutex_lock(m);
	lv2_cond_wait(c, 0);
}
#endif

#if HOW == 3
struct segment {
	uint32_t type, ls, size, pad, from, pad2;
};
struct image {
	uint32_t type, entry, segments;
	int32_t count;
};

static void wait_for_spu(void)
{
	static struct segment segment;
	static struct image image;
	static uint32_t group_attr[4], thread_attr[3];
	static uint64_t args[4];
	uint32_t group = 0, thread = 0, cause = 0, status = 0;
	int64_t r;
	segment = (struct segment){ .type = 1, .size = sizeof spu_code, .from = lv2_ptr(spu_code) };
	image = (struct image){ .type = 0, .segments = lv2_ptr(&segment), .count = 1 };
	r = LV2_SC(sys_spu_initialize, 1, 0);
	CHECK(r == 0, r);
	group_attr[0] = 6;
	group_attr[1] = lv2_ptr("still");
	r = LV2_SC(sys_spu_thread_group_create, lv2_ptr(&group), 1, 100, lv2_ptr(group_attr));
	CHECK(r == 0, r);
	thread_attr[0] = lv2_ptr("still");
	thread_attr[1] = 6;
	r = LV2_SC(sys_spu_thread_initialize, lv2_ptr(&thread), group, 0, lv2_ptr(&image), lv2_ptr(thread_attr),
		   lv2_ptr(args));
	CHECK(r == 0, r);
	r = LV2_SC(sys_spu_thread_group_start, group);
	CHECK(r == 0, r);
	r = LV2_SC(sys_spu_thread_group_join, group, lv2_ptr(&cause), lv2_ptr(&status));
	CHECK(r == 0, r);
}
#endif

#if HOW == 4
static void beater(void *arg)
{
	(void)arg;
	for (;;) {
		lv2_heartbeat();
		LV2_SC(sys_timer_usleep, 50000u);
	}
}
#endif

#if HOW == 5
static void never_closes(void)
{
	for (;;)
		LV2_SC(sys_timer_usleep, 1000000u);
}
#endif

void CTIL_N(main)(void)
{
#if HOW == 4
	uint64_t id;
	CHECK(lv2_thread_start(&id, beater, NULL, 1000, 0x4000, "beater") == 0, 0);
#elif HOW == 5
	lv2_closer(never_closes);
#endif
	lv2_heartbeat();
#if HOW == 1
	while (CTIL_N(host_mem_read32)(0x02000040u) == 0) {
	}
#elif HOW == 3
	wait_for_spu();
#elif HOW == 6
	{
		uint32_t i;
		for (i = 0; i < 6; i++) {
			LV2_SC(sys_timer_usleep, 700000u);
			lv2_heartbeat();
		}
	}
#elif HOW == 7
	LV2_SC(sys_timer_usleep, 3000000u);
#else
	wait_for_ever();
#endif
#if HOW < 6
	lv2_puts("still: it went on\n");
	check_failed = 1;
#endif
	check_end("still");
}
