/* rsxio.c - lv2rsx_host_io non-overlap, lv2rsx_host_submit RW semaphore/ref fence, flip_gen, and timeout dump (#4676).
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "winlv2.h"

static int ranges_overlap(uint32_t a, uint32_t an, uint32_t b, uint32_t bn)
{
	return (uint64_t)a < (uint64_t)b + bn && (uint64_t)b < (uint64_t)a + an;
}

void CTIL_N(main)(void)
{
	uint32_t vram_bytes = 0, io_off = 0, io_bytes = 0, io_addr;
	uint32_t io_off2 = 0, io_bytes2 = 0, io_addr2;
	uint32_t pic1, pic2;
	static const uint32_t ok_cmd[] = {
		(1u << 18) | 0x0000u, 0x31337000u, /* NV4097_SET_OBJECT */
		(1u << 18) | 0x0100u, 0u           /* NV4097_NO_OPERATION */
	};
	static const uint32_t stall_cmd[] = {
		(1u << 18) | 0x0060u, 0x66616661u, /* NV406E_SET_CONTEXT_DMA_SEMAPHORE */
		(1u << 18) | 0x0064u, 0x0080u,     /* NV406E_SEMAPHORE_OFFSET (unused slot 8) */
		(1u << 18) | 0x0068u, 0x12345678u  /* NV406E_SEMAPHORE_ACQUIRE (never released) */
	};
	int32_t rc;
	uint32_t local = lv2win_open(&vram_bytes);
	CHECK(local != 0, local);
	CHECK(vram_bytes != 0, vram_bytes);
	io_addr = lv2rsx_host_io(&io_off, &io_bytes);
	CHECK(io_addr != 0, io_addr);
	CHECK(io_bytes >= 0x200000u, io_bytes);
	/* First picture asked after lv2rsx_host_io (1 MiB) must not overlap the RSX host IO arena. */
	pic1 = lv2win_picture(0x100000u);
	CHECK(pic1 != 0, pic1);
	CHECK(!ranges_overlap(io_addr, io_bytes, pic1, 0x100000u), pic1);
	/* A grown picture (2 MiB) must not overlap the RSX host IO arena or pic1 either. */
	pic2 = lv2win_picture(0x200000u);
	CHECK(pic2 != 0, pic2);
	CHECK(!ranges_overlap(io_addr, io_bytes, pic2, 0x200000u), pic2);
	CHECK(!ranges_overlap(pic1, 0x100000u, pic2, 0x200000u), pic2);
	/* Repeated lv2rsx_host_io returns the exact same mapped arena. */
	io_addr2 = lv2rsx_host_io(&io_off2, &io_bytes2);
	CHECK(io_addr2 == io_addr, io_addr2);
	CHECK(io_off2 == io_off, io_off2);
	CHECK(io_bytes2 == io_bytes, io_bytes2);
	/* flip_gen starts at 0 before any flip; empty submit is refused. */
	CHECK(lv2rsx_host_flip_gen() == 0, lv2rsx_host_flip_gen());
	rc = lv2rsx_host_submit(ok_cmd, 0);
	CHECK(rc == -1, rc);
	/* A valid NV4097 list completes through the RW semaphore handle (0x66606660) and REF fence. */
	rc = lv2rsx_host_submit(ok_cmd, 4);
	CHECK(rc == 0, rc);
	/* A second back-to-back submit also completes cleanly after GET reaches PUT. */
	rc = lv2rsx_host_submit(ok_cmd, 4);
	CHECK(rc == 0, rc);
	/* A blocked semaphore times out, logs PUT/GET/REF and FIFO words ending at GET, and latches timeout. */
	rc = lv2rsx_host_submit(stall_cmd, 6);
	CHECK(rc == -2, rc);
	rc = lv2rsx_host_submit(ok_cmd, 4);
	CHECK(rc == -2, rc);
	check_end("rsxio");
}
