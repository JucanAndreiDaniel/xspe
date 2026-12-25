/* watchdog.c - opt-in --rsx-watchdog N heartbeat thread: clean stop/join on progress, sys_sm_shutdown (379) on stall.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include "check.h"
#include "winlv2.h"

#define EA 0x02000000u

#ifndef STALL
static const uint32_t noop_cmd[] = {
	(1u << 18) | 0x0000u, 0x31337000u, /* NV4097_SET_OBJECT */
	(1u << 18) | 0x0100u, 0u           /* NV4097_NO_OPERATION */
};
#endif

void CTIL_N(main)(void)
{
	uint32_t vram_bytes = 0, local, i;
	local = lv2win_open(&vram_bytes);
	CHECK(local != 0, local);
#ifdef STALL
	/* Stall without advancing heartbeat; the 1 s watchdog must fire, release RSX, call sys_sm_shutdown, and exit 70. */
	CHECK(CTIL_N(host_arg)(0, EA, 32) == -1, 0);
	for (i = 0; i < 50u; i++)
		LV2_SC(sys_timer_usleep, 100000u);
	lv2_puts("watchdog: did not fire\n");
	check_failed = 1;
	check_end("watchdog");
#else
	/* --rsx-watchdog 1 was stripped from args[]; --keep-me remains. */
	{
		char got[32];
		int32_t n = CTIL_N(host_arg)(0, EA, sizeof got - 1);
		CHECK(n == 9, n);
		if (n > 0) {
			CTIL_N(host_mem_get)((uint8_t *)got, EA, (uint32_t)n);
			got[n] = 0;
			CHECK(strcmp(got, "--keep-me") == 0, 0);
		}
		CHECK(CTIL_N(host_arg)(1, EA, sizeof got - 1) == -1, 0);
	}
	/* Advance heartbeat for 1.5 s (> 1 s limit): watchdog must stay quiet and join cleanly on exit. */
	for (i = 0; i < 15u; i++) {
		CHECK(lv2rsx_host_submit(noop_cmd, 4) == 0, i);
		lv2_heartbeat();
		LV2_SC(sys_timer_usleep, 100000u);
	}
	check_end("watchdog");
#endif
}
