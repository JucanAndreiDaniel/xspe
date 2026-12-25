/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Freed XCC_SYS_MAP ranges are recycled and zeroed across > 64 GiB cumulative
 * allocations (CBC_MAP_ROOM = 64 GiB, issue #4895): tests coalescing, double-unmap
 * rejection, interior hole reuse with a pinned tail block, zero-page guarantee,
 * and > 64 GiB cumulative malloc/free past malloc.c's 16 MiB KEPT threshold. */
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <xcc/sys.h>

static void *
sys_map(size_t n)
{
	long long r = __xcc_sys(XCC_SYS_MAP, (long long)n, 0, 0, 0, 0, 0);

	return r < 0 ? NULL : (void *)(uintptr_t)r;
}

static long long
sys_unmap(void *p, size_t n)
{
	return __xcc_sys(XCC_SYS_UNMAP, (long long)(uintptr_t)p, (long long)n, 0, 0, 0, 0);
}

static int
check_all_zero(const unsigned char *p, size_t n)
{
	const uint64_t *w = (const uint64_t *)p;
	size_t nw = n / sizeof(uint64_t), i;

	for (i = 0; i < nw; i++)
		if (w[i] != 0)
			return 0;
	return 1;
}

int
main(void)
{
	const size_t mb4 = 4u << 20;
	const size_t mb16 = 16u << 20;
	const size_t mb20 = 20u << 20;
	unsigned char *a, *b, *c, *d, *e, *pin;
	int i;

	/* Phase 1: coalescing, double-unmap rejection, and full zero-page check */
	a = sys_map(mb4);
	b = sys_map(mb4);
	c = sys_map(mb4);
	d = sys_map(mb4);
	if (!a || !b || !c || !d) {
		printf("phase 1: initial map failed\n");
		return 1;
	}
	memset(a, 0xA5, mb4);
	memset(b, 0x5A, mb4);
	memset(c, 0x3C, mb4);
	memset(d, 0xC3, mb4);
	if (sys_unmap(b, mb4) != 0) {
		printf("phase 1: unmap b failed\n");
		return 1;
	}
	if (sys_unmap(b, mb4) != -EINVAL) {
		printf("phase 1: double unmap b did not return -EINVAL\n");
		return 1;
	}
	if (sys_unmap(d, mb4) != 0 || sys_unmap(c, mb4) != 0 || sys_unmap(a, mb4) != 0) {
		printf("phase 1: unmap d/c/a failed\n");
		return 1;
	}
	e = sys_map(mb16);
	if (e != a) {
		printf("phase 1: coalesced 16 MiB did not reuse base address\n");
		return 1;
	}
	if (!check_all_zero(e, mb16)) {
		printf("phase 1: recycled 16 MiB span was not zeroed\n");
		return 1;
	}
	if (sys_unmap(e, mb16) != 0) {
		printf("phase 1: unmap e failed\n");
		return 1;
	}

	/* Phase 2: 80 GiB cumulative via interior hole reuse (pinned tail prevents bump rewind) */
	a = sys_map(mb20);
	pin = sys_map(mb20);
	if (!a || !pin || sys_unmap(a, mb20) != 0) {
		printf("phase 2: setup failed\n");
		return 1;
	}
	pin[0] = 0x77;
	for (i = 0; i < 4096; i++) {
		uint64_t *p = sys_map(mb20);
		uint64_t tag = (uint64_t)(i + 1) * 0x0101010101010101ULL;

		if (p == NULL) {
			printf("phase 2: round %d OOM\n", i);
			return 1;
		}
		if (p[0] != 0 || p[mb20 / 16] != 0 || p[mb20 / 8 - 1] != 0) {
			printf("phase 2: round %d recycled span not zeroed\n", i);
			return 1;
		}
		p[0] = tag;
		p[mb20 / 16] = tag;
		p[mb20 / 8 - 1] = tag;
		if (sys_unmap(p, mb20) != 0) {
			printf("phase 2: round %d unmap failed\n", i);
			return 1;
		}
	}
	if (pin[0] != 0x77 || sys_unmap(pin, mb20) != 0) {
		printf("phase 2: pin corrupted or unmap failed\n");
		return 1;
	}

	/* Phase 3: 80 GiB cumulative large malloc/free past KEPT (16 MiB) */
	for (i = 0; i < 4096; i++) {
		unsigned char *p = malloc(mb20);

		if (p == NULL) {
			printf("phase 3: round %d malloc OOM\n", i);
			return 1;
		}
		p[0] = (unsigned char)(i + 1);
		p[mb20 / 2] = (unsigned char)(i + 2);
		p[mb20 - 1] = (unsigned char)(i + 3);
		free(p);
	}
	printf("cbc_map recycle: 16 MiB coalesce/zero + 80 GiB interior + 80 GiB malloc ok\n");
	return 0;
}
