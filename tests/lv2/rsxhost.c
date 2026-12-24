/* rsxhost.c - three-step LV2 hardware probe of lv2rsx_host_submit and hostdraw.lisp (#4676):
 *   1. rsx-hd-emit-init
 *   2. rsx-hd-emit-clear + rsx-hd-emit-copy (off-screen readback)
 *   3. rsx-hd-emit-draw (one grvrsx triangle) + rsx-hd-emit-copy (off-screen readback)
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "rsxhostcode.h"
#define PICTURE_BYTES (RSXHOST_SIZE * RSXHOST_SIZE * 4u)
#include "rsxprobe.h"

#define UNTOUCHED 0xFF804000u
enum { RSXHOST_VTX_IO = 0x10000u, RSXHOST_RB_IO = 0x20000u };

static uint32_t cmd_buf[4096];

/* Submit a list normally, or method-by-method when built with -DDRAW_EACH=1 (same pattern as tests/lv2/draw.c). */
static int64_t submit_step(const uint32_t *words, uint32_t n, const struct rsx_item *items, uint32_t items_n)
{
#if DRAW_EACH
	enum { PAUSE_US = 3000 };
	uint32_t i, k, m;
	(void)n;
	for (i = 0; i < items_n; i += m) {
		int64_t r;
		uint32_t length = items[i].n;
		m = 1;
		if (!strcmp(items[i].name, "NV4097_SET_BEGIN_END"))
			do
				length += items[i + m].n;
			while (i + ++m < items_n && strcmp(items[i + m - 1].name, "NV4097_SET_BEGIN_END"));
		else if (!strcmp(items[i].name, "NV0039_OFFSET_IN"))
			while (i + m < items_n && strcmp(items[i + m - 1].name, "NV0039_BUFFER_NOTIFY"))
				length += items[i + m++].n;
		lv2_puts("each: TRYING ");
		lv2_puts(items[i].name);
		for (k = 1; k < items[i].n && k < 5; k++) {
			lv2_putc(' ');
			CTIL_N(host_write_hex)(words[items[i].at + k], 8);
		}
		lv2_putc('\n');
		r = lv2rsx_host_submit(words + items[i].at, length);
		LV2_SC(sys_timer_usleep, PAUSE_US);
		if (r == 0 && !info_changed(1))
			continue;
		lv2_puts(r ? "each: NOT TAKEN: " : "each: THE DRIVER SAYS SOMETHING AFTER ");
		lv2_puts(items[i].name);
		lv2_putc('\n');
		info_changed(1);
		info_events();
		return r ? r : -1;
	}
	return 0;
#else
	(void)items;
	(void)items_n;
	return lv2rsx_host_submit(words, n);
#endif
}

static int check_clear(const volatile uint32_t *rb)
{
	uint32_t i, wrong = 0;
	for (i = 0; i < RSXHOST_SIZE * RSXHOST_SIZE; i++)
		if (rb[i] != RSXHOST_GROUND)
			wrong++;
	step("CLEAR PIXELS MATCH GROUND");
	done(wrong);
	CHECK(wrong == 0, wrong);
	return wrong == 0 ? 0 : -1;
}

static int check_draw(const volatile uint32_t *rb)
{
	uint32_t x, y, inside = 0, outside = 0;
	const uint32_t mid = rb[24u * RSXHOST_SIZE + 24u];
	const uint32_t corner = rb[56u * RSXHOST_SIZE + 56u];
	for (y = 0; y < RSXHOST_SIZE; y++)
		for (x = 0; x < RSXHOST_SIZE; x++) {
			const uint32_t p = rb[y * RSXHOST_SIZE + x];
			if (p == RSXHOST_COLOUR)
				inside++;
			else if (p == RSXHOST_GROUND)
				outside++;
		}
	step("TRIANGLE PIXELS DRAWN");
	note(" ", inside, " IN");
	note(" ", outside, " OUT");
	done(mid != RSXHOST_COLOUR || corner != RSXHOST_GROUND || inside < 400u || outside < 3000u);
	CHECK(mid == RSXHOST_COLOUR, mid);
	CHECK(corner == RSXHOST_GROUND, corner);
	CHECK(inside >= 400u && inside <= 600u, inside);
	CHECK(inside + outside == RSXHOST_SIZE * RSXHOST_SIZE, inside + outside);
	return (mid == RSXHOST_COLOUR && corner == RSXHOST_GROUND && inside >= 400u &&
		inside + outside == RSXHOST_SIZE * RSXHOST_SIZE) ? 0 : -1;
}

void CTIL_N(main)(void)
{
	uint64_t id = 0;
	uint32_t vram_off = 0, vram_bytes = 0, io_off = 0, io_bytes = 0;
	uint32_t vram_addr, io_addr, i;
	volatile uint32_t *rb;
	int64_t r = lv2_thread_start(&id, limit, 0, 500, 0x4000, "limit");
	CHECK(r == 0, r);
	probe_begin("RSX HOST PRESENTER THREE STEPS");
	CHECK(local != 0, local);
	if (!local) {
		check_end("rsxhost");
		return;
	}
	vram_addr = lv2rsx_host_vram(&vram_off, &vram_bytes);
	io_addr = lv2rsx_host_io(&io_off, &io_bytes);
	CHECK(vram_addr != 0 && vram_off == RSXHOST_VRAM, vram_off);
	CHECK(io_addr != 0 && io_bytes >= RSXHOST_RB_IO + PICTURE_BYTES, io_bytes);
	if (!vram_addr || !io_addr) {
		probe_end();
		check_end("rsxhost");
		return;
	}
	/* Upload compiled fragment program into VRAM and 3 clip-space vertices into IO. */
	put((volatile uint32_t *)(uintptr_t)(vram_addr + (RSXHOST_FP - vram_off)),
	    rsxhost_fp, sizeof rsxhost_fp / sizeof rsxhost_fp[0]);
	put((volatile uint32_t *)(uintptr_t)(io_addr + RSXHOST_VTX_IO),
	    rsxhost_verts, sizeof rsxhost_verts / sizeof rsxhost_verts[0]);
	rb = (volatile uint32_t *)(uintptr_t)(io_addr + RSXHOST_RB_IO);
	for (i = 0; i < RSXHOST_SIZE * RSXHOST_SIZE; i++) {
		at_local(RSXHOST_SURF)[i] = UNTOUCHED;
		rb[i] = UNTOUCHED;
	}
	__asm__ __volatile__("sync" : : : "memory");
	info_changed(0);
	no_flips();

	/* Step 1: hostdraw init list */
	step("STEP 1: HOST INIT");
	r = lv2rsx_host_submit(rsxhost_init, RSXHOST_INIT_N);
	done(r);
	CHECK(r == 0, r);
	/* Verify the fence tail bound LABELS_RW (0x66606660) to NV4097_SET_CONTEXT_DMA_SEMAPHORE (0x01A4). */
	if (r == 0) {
		CHECK(word(io + HOST_FIFO_BASE + RSXHOST_INIT_N * 4u) == COMMAND(0x01A4),
		      word(io + HOST_FIFO_BASE + RSXHOST_INIT_N * 4u));
		CHECK(word(io + HOST_FIFO_BASE + (RSXHOST_INIT_N + 1u) * 4u) == LABELS_RW,
		      word(io + HOST_FIFO_BASE + (RSXHOST_INIT_N + 1u) * 4u));
	}

	/* Step 2: hostdraw clear + copy to off-screen IO readback buffer */
	if (r == 0) {
		memcpy(cmd_buf, rsxhost_clear_copy, RSXHOST_CLEAR_N * 4u);
		cmd_buf[RSXHOST_CLEAR_DST_IDX] = io_off + RSXHOST_RB_IO;
		step("STEP 2: HOST CLEAR AND COPY");
		r = submit_step(cmd_buf, RSXHOST_CLEAR_N, rsxhost_clear_copy_items, RSXHOST_CLEAR_COPY_ITEMS_N);
		done(r);
		CHECK(r == 0, r);
		if (r == 0)
			r = check_clear(rb);
	}

	/* Step 3: hostdraw one triangle + copy to off-screen IO readback buffer */
	if (r == 0) {
		for (i = 0; i < RSXHOST_SIZE * RSXHOST_SIZE; i++)
			rb[i] = UNTOUCHED;
		__asm__ __volatile__("sync" : : : "memory");
		memcpy(cmd_buf, rsxhost_draw_copy, RSXHOST_DRAW_N * 4u);
		cmd_buf[RSXHOST_DRAW_VA0_IDX] = 0x80000000u | (io_off + RSXHOST_VTX_IO);
		cmd_buf[RSXHOST_DRAW_DST_IDX] = io_off + RSXHOST_RB_IO;
		step("STEP 3: HOST TRIANGLE AND COPY");
		r = submit_step(cmd_buf, RSXHOST_DRAW_N, rsxhost_draw_copy_items, RSXHOST_DRAW_COPY_ITEMS_N);
		done(r);
		CHECK(r == 0, r);
		if (r == 0)
			r = check_draw(rb);
	}

	if (r != 0) {
		info_changed(1);
		info_events();
		give_back();
	} else {
		flips_again();
	}
	probe_end();
	check_end("rsxhost");
}
