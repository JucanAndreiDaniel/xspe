/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Recolour 2-address RMW/copy affinity (tools/cbcaot/recolour.lisp) and bottom-tested loop
 * LICM/IV optimisation (tools/xcc/src/opt.lisp, #3063): verifies FNV+CRC constant-entry loops,
 * explicit do-while loops (including n = 1), constant-trip byte sums, and RMW chains. */
#include <stddef.h>
#include <stdint.h>

static uint8_t g_buf[256];
static uint32_t g_crc_tab[256];

static void
init_tables(void)
{
	size_t i;
	int k;
	uint32_t x = 2463534242u;

	for (i = 0; i < 256; i++) {
		uint32_t c = (uint32_t)i;
		for (k = 0; k < 8; k++)
			c = c & 1 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
		g_crc_tab[i] = c;
	}
	for (i = 0; i < 256; i++) {
		x ^= x << 13;
		x ^= x >> 17;
		x ^= x << 5;
		g_buf[i] = (uint8_t)x;
	}
}

__attribute__((noinline))
uint64_t
fnv_crc_const(const uint8_t *d, const uint32_t *t)
{
	uint64_t fnv = 1469598103934665603ull;
	uint32_t crc = 0xFFFFFFFFu;
	size_t i;

	for (i = 0; i < 256; i++) {
		fnv = (fnv ^ d[i]) * 1099511628211ull;
		crc = t[(crc ^ d[i]) & 0xFFu] ^ (crc >> 8);
	}
	return fnv ^ (uint64_t)(crc ^ 0xFFFFFFFFu);
}

__attribute__((noinline))
uint64_t
do_while_licm(const uint8_t *d, size_t n)
{
	uint64_t h = 0xCBF29CE484222325ull;
	uint32_t local_tab[16];
	size_t i;

	for (i = 0; i < 16; i++)
		local_tab[i] = (uint32_t)(i * 0x9E3779B1u + 7u);
	i = 0;
	do {
		h ^= (uint64_t)d[i];
		h *= 1099511628211ull;
		h ^= (uint64_t)local_tab[i & 15u];
		i++;
	} while (i < n);
	return h;
}

__attribute__((noinline))
long long
sum_const_bytes(const uint8_t *c)
{
	long long total = 0;
	int i;

	for (i = 0; i < 256; i++)
		total += c[i];
	return total;
}

__attribute__((noinline))
uint64_t
rmw_chain(const uint8_t *d, size_t n)
{
	uint64_t a = 0x123456789ABCDEF0ull;
	uint64_t b = 0x0FEDCBA987654321ull;
	size_t i;

	for (i = 0; i < n; i++) {
		uint64_t v = d[i];
		a = (a ^ v) + b;
		b = (b ^ a) * 0x100000001B3ull;
		a = (a >> 3) ^ (b << 5);
	}
	return a ^ b;
}

const int ncheck = 5;

uint64_t
check(int k)
{
	init_tables();
	switch (k) {
	case 0:
		return fnv_crc_const(g_buf, g_crc_tab);
	case 1:
		return do_while_licm(g_buf, 1);
	case 2:
		return do_while_licm(g_buf, 37);
	case 3:
		return (uint64_t)sum_const_bytes(g_buf);
	case 4:
		return rmw_chain(g_buf, 128);
	}
	return 0;
}
