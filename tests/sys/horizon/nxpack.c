/* SPDX-License-Identifier: GPL-3.0-or-later
 * nxpack: the Switch's executable formats made from an ELF of tests/sys/horizon
 * (assembled with llvm-mc, linked by ld.lld with module.ld), for the loader's
 * tests. No game content: the inputs are this directory's assembly.
 *
 *   nxpack nro IN.elf OUT.nro    the image, uncompressed, its header at 0x10
 *   nxpack nso IN.elf OUT.nso    the three segments, each one LZ4 block
 *   nxpack npdm OUT.npdm         a 64-bit program's NPDM, with an ACI0
 *
 * The ELF's three PT_LOADs are the text, the read-only data and the data
 * (module.ld), from address 0, each on a page boundary. The formats are
 * Switchbrew's "NRO", "NSO" and "NPDM" pages; LZ4's block format is
 * lz4_Block_format.md ([LZ4BLOCK] in docs/refs.md): this compressor finds
 * matches of at least 4 bytes with a hash of 4 bytes, and keeps the rules
 * that the last 5 bytes are literals and that the last match starts 12 bytes
 * or more before the end. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t *slurp(const char *path, size_t *size)
{
	FILE *f = fopen(path, "rb");
	uint8_t *b;
	long n;
	if (!f || fseek(f, 0, SEEK_END) || (n = ftell(f)) < 0 || fseek(f, 0, SEEK_SET)) {
		fprintf(stderr, "nxpack: cannot read %s\n", path);
		exit(1);
	}
	b = malloc((size_t)n + 1);
	if (!b || fread(b, 1, (size_t)n, f) != (size_t)n) {
		fprintf(stderr, "nxpack: cannot read %s\n", path);
		exit(1);
	}
	fclose(f);
	*size = (size_t)n;
	return b;
}

static void spit(const char *path, const uint8_t *b, size_t n)
{
	FILE *f = fopen(path, "wb");
	if (!f || fwrite(b, 1, n, f) != n || fclose(f)) {
		fprintf(stderr, "nxpack: cannot write %s\n", path);
		exit(1);
	}
}

static uint32_t ld32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static uint64_t ld64(const uint8_t *p) { return ld32(p) | (uint64_t)ld32(p + 4) << 32; }
static uint16_t ld16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }
static void st32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24); }
static void st64(uint8_t *p, uint64_t v) { st32(p, (uint32_t)v); st32(p + 4, (uint32_t)(v >> 32)); }

/* the module: its image (text, ro, data by address) and the segments */
struct module {
	uint8_t *image;
	uint32_t size, off[3], len[3], bss;
};

static void read_elf(const char *path, struct module *m)
{
	size_t n;
	uint8_t *e = slurp(path, &n);
	uint64_t phoff = ld64(e + 0x20);
	unsigned phnum = ld16(e + 0x38), k = 0, i;
	if (n < 0x40 || memcmp(e, "\x7f" "ELF\x02\x01", 6) || ld16(e + 0x12) != 183) {
		fprintf(stderr, "nxpack: %s is not an AArch64 ELF64\n", path);
		exit(1);
	}
	memset(m, 0, sizeof *m);
	for (i = 0; i < phnum; i++) {
		const uint8_t *ph = e + phoff + (uint64_t)i * 56;
		if (ld32(ph) != 1)
			continue;
		if (k == 3) {
			fprintf(stderr, "nxpack: %s has more than three PT_LOADs\n", path);
			exit(1);
		}
		m->off[k] = (uint32_t)ld64(ph + 0x10);
		m->len[k] = (uint32_t)ld64(ph + 0x20);
		if (k == 2)
			m->bss = (uint32_t)(ld64(ph + 0x28) - ld64(ph + 0x20));
		if (!m->image) {
			m->image = calloc(1, 64u << 20);
		}
		memcpy(m->image + m->off[k], e + ld64(ph + 8), m->len[k]);
		k++;
	}
	if (k != 3 || m->off[0] != 0 || (m->off[1] & 0xFFF) || (m->off[2] & 0xFFF)) {
		fprintf(stderr, "nxpack: %s is not laid out as module.ld does\n", path);
		exit(1);
	}
	/* the text and the read-only data run to the next segment */
	m->len[0] = m->off[1];
	m->len[1] = m->off[2] - m->off[1];
	m->size = m->off[2] + m->len[2];
	free(e);
}

/* LZ4: one block of IN (N bytes) into OUT -> its size */
static size_t lz4_block(const uint8_t *in, size_t n, uint8_t *out)
{
	static uint32_t table[1 << 12];
	size_t ip = 0, anchor = 0, op = 0;
	memset(table, 0xFF, sizeof table);
	while (n >= 13 && ip + 12 < n) {
		uint32_t h = (ld32(in + ip) * 2654435761u) >> 20, cand = table[h];
		size_t lits, len, l;
		table[h] = (uint32_t)ip;
		if (cand == 0xFFFFFFFFu || ip - cand > 0xFFFF || ld32(in + cand) != ld32(in + ip)) {
			ip++;
			continue;
		}
		len = 4;
		while (ip + len + 5 < n && in[cand + len] == in[ip + len])
			len++;
		lits = ip - anchor;
		out[op++] = (uint8_t)((lits >= 15 ? 15 : lits) << 4 | (len - 4 >= 15 ? 15 : len - 4));
		if (lits >= 15) {
			for (l = lits - 15; l >= 255; l -= 255)
				out[op++] = 255;
			out[op++] = (uint8_t)l;
		}
		memcpy(out + op, in + anchor, lits);
		op += lits;
		out[op++] = (uint8_t)(ip - cand);
		out[op++] = (uint8_t)((ip - cand) >> 8);
		if (len - 4 >= 15) {
			for (l = len - 4 - 15; l >= 255; l -= 255)
				out[op++] = 255;
			out[op++] = (uint8_t)l;
		}
		ip += len;
		anchor = ip;
	}
	/* the last literals */
	{
		size_t lits = n - anchor, l;
		out[op++] = (uint8_t)((lits >= 15 ? 15 : lits) << 4);
		if (lits >= 15) {
			for (l = lits - 15; l >= 255; l -= 255)
				out[op++] = 255;
			out[op++] = (uint8_t)l;
		}
		memcpy(out + op, in + anchor, lits);
		op += lits;
	}
	return op;
}

/* the module id: a fixed pattern of this test, not a build's */
static void module_id(uint8_t *p)
{
	for (int i = 0; i < 32; i++)
		p[i] = (uint8_t)(0xA0 + i);
}

int main(int argc, char **argv)
{
	struct module m;
	if (argc == 3 && !strcmp(argv[1], "npdm")) {
		uint8_t npdm[0xC0] = {0};
		memcpy(npdm, "META", 4);
		npdm[0x0C] = 1 | 3 << 1;        /* 64-bit, a 39-bit space */
		npdm[0x0E] = 44;                /* the main thread's priority */
		npdm[0x0F] = 0;                 /* its core */
		st32(npdm + 0x1C, 0x40000);     /* its stack */
		memcpy(npdm + 0x20, "xspe-test", 9);
		st32(npdm + 0x70, 0x80);        /* the ACI */
		st32(npdm + 0x74, 0x40);
		memcpy(npdm + 0x80, "ACI0", 4);
		st64(npdm + 0x90, 0x0100000000001234ull);
		spit(argv[2], npdm, sizeof npdm);
		return 0;
	}
	if (argc != 4 || (strcmp(argv[1], "nro") && strcmp(argv[1], "nso"))) {
		fprintf(stderr, "usage: nxpack nro|nso IN.elf OUT | nxpack npdm OUT\n");
		return 1;
	}
	read_elf(argv[2], &m);
	if (!strcmp(argv[1], "nro")) {
		uint8_t *h = m.image;
		memcpy(h + 0x10, "NRO0", 4);
		st32(h + 0x14, 0);
		st32(h + 0x18, m.size);
		st32(h + 0x1C, 0);
		for (int i = 0; i < 3; i++) {
			st32(h + 0x20 + 8 * i, m.off[i]);
			st32(h + 0x24 + 8 * i, m.len[i]);
		}
		st32(h + 0x38, m.bss);
		module_id(h + 0x40);
		spit(argv[3], m.image, m.size);
	} else {
		uint8_t *out = calloc(1, 0x100 + 3 * (64u << 20) / 16);
		size_t at = 0x100;
		memcpy(out, "NSO0", 4);
		st32(out + 0x0C, 7);            /* the three segments compressed, none hashed */
		for (int i = 0; i < 3; i++) {
			size_t z = lz4_block(m.image + m.off[i], m.len[i], out + at);
			st32(out + 0x10 + 0x10 * i, (uint32_t)at);
			st32(out + 0x14 + 0x10 * i, m.off[i]);
			st32(out + 0x18 + 0x10 * i, m.len[i]);
			st32(out + 0x60 + 4 * i, (uint32_t)z);
			at += z;
		}
		st32(out + 0x3C, m.bss);
		module_id(out + 0x40);
		spit(argv[3], out, at);
	}
	return 0;
}
