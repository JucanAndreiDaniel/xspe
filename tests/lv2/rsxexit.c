/* rsxexit.c - clean RSX teardown (bounded idle wait + sys_rsx_context_free) on normal and fatal/exit-70 paths.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "winlv2.h"

static const uint32_t noop_cmd[] = {
	(1u << 18) | 0x0000u, 0x31337000u, /* NV4097_SET_OBJECT */
	(1u << 18) | 0x0100u, 0u           /* NV4097_NO_OPERATION */
};

/* Registered BEFORE lv2win_open so LIFO teardown runs lv2rsx_close first, then this verifier. */
static void verify_rsx_closed(void)
{
	uint32_t off = 0, len = 0;
	if (lv2rsx_host_vram(&off, &len) != 0 || lv2rsx_host_io(&off, &len) != 0 ||
	    lv2rsx_host_submit(noop_cmd, 4) != -1) {
		lv2_puts("rsxexit: RSX still open at exit\n");
		return;
	}
	lv2_puts("rsxexit: closed ok\n");
}

void CTIL_N(main)(void)
{
	uint32_t vram_bytes = 0, off = 0, len = 0, local;
	int32_t rc;
	lv2_closer(verify_rsx_closed);
	local = lv2win_open(&vram_bytes);
	CHECK(local != 0, local);
	CHECK(vram_bytes != 0, vram_bytes);
	CHECK(lv2rsx_host_vram(&off, &len) != 0, off);
	CHECK(lv2rsx_host_io(&off, &len) != 0, off);
	rc = lv2rsx_host_submit(noop_cmd, 4);
	CHECK(rc == 0, rc);
	CHECK(lv2win_idle() == 0, 0);
#ifdef FATAL_EXIT
	lv2_fatal("simulated fatal error", "rsxexit");
#else
	check_end("rsxexit");
#endif
}
