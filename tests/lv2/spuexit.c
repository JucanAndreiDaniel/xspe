/* spuexit.c - active Cell SPU thread group teardown (terminate + join + destroy) on normal and fatal/exit-70 paths,
 * plus early xspe.log / timebase initialisation before __init_array constructors.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "lv2sc.h"
#include "spuexitcode.h"

struct segment {
	uint32_t type, ls, size, pad, from, pad2;
};
struct image {
	uint32_t type, entry, segments;
	int32_t count;
};

static uint32_t test_group;
static int ctor_ran;

/* Runs from __init_array before CTIL_N(main): verifies xspe.log is already open and lv2_tick_hz is already set. */
static void __attribute__((constructor)) early_ctor(void)
{
	if (lv2_tick_hz != 0)
		ctor_ran = 1;
	lv2_puts("spuexit: ctor\n");
}

/* Registered BEFORE lv2_spu_group_set so LIFO teardown runs spu_group_close first, then this verifier. */
static void verify_spu_closed(void)
{
	int64_t r = LV2_SC(sys_spu_thread_group_destroy, test_group);
	if ((uint32_t)r != LV2_ESRCH) {
		lv2_puts("spuexit: SPU group still alive at exit\n");
		return;
	}
	lv2_puts("spuexit: closed ok\n");
}

void CTIL_N(main)(void)
{
	static struct segment segment;
	static struct image image;
	static uint32_t group_attr[4], thread_attr[3];
	static uint64_t args[4];
	uint32_t group = 0, thread = 0;
	int64_t r;
	CHECK(ctor_ran == 1, ctor_ran);
	lv2_closer(verify_spu_closed);
	segment = (struct segment){ .type = 1, .size = sizeof spu_code, .from = lv2_ptr(spu_code) };
	image = (struct image){ .type = 0, .segments = lv2_ptr(&segment), .count = 1 };
	r = LV2_SC(sys_spu_initialize, 1, 0);
	CHECK(r == 0, r);
	group_attr[0] = 8;
	group_attr[1] = lv2_ptr("spuexit");
	r = LV2_SC(sys_spu_thread_group_create, lv2_ptr(&group), 1, 100, lv2_ptr(group_attr));
	CHECK(r == 0, r);
	test_group = group;
	lv2_spu_group_set(group);
	thread_attr[0] = lv2_ptr("spuexit");
	thread_attr[1] = 8;
	r = LV2_SC(sys_spu_thread_initialize, lv2_ptr(&thread), group, 0, lv2_ptr(&image), lv2_ptr(thread_attr),
		   lv2_ptr(args));
	CHECK(r == 0, r);
	r = LV2_SC(sys_spu_thread_group_start, group);
	CHECK(r == 0, r);
#ifdef FATAL_EXIT
	lv2_fatal("simulated fatal error", "spuexit");
#else
	check_end("spuexit");
#endif
}
