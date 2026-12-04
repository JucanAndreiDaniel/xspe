/* ctil's value word (src/value.h): Liz's edges, the range's ends and a stride through it, both ways; the
 * whole round trip is ucas's proof, this checks the macros and the code agree with it where it matters most.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include <inttypes.h>
#include <stdio.h>

#include "../src/value.h"

static int failed;

static void value(int64_t v)
{
	uint32_t w;
	if (!ctil_imm_fits(v))
		return;
	w = ctil_imm_encode(v);
	if (!ctil_is_imm(w) || ctil_imm_decode(w) != v) {
		printf("value %" PRId64 ": word %08" PRIX32 ", back %" PRId64 "\n", v, w, ctil_imm_decode(w));
		failed++;
	}
}

static void word(uint32_t w)
{
	if (!ctil_is_imm(w))
		return;
	if (!ctil_imm_fits(ctil_imm_decode(w)) || ctil_imm_encode(ctil_imm_decode(w)) != w) {
		printf("word %08" PRIX32 ": value %" PRId64 ", back %08" PRIX32 "\n", w, ctil_imm_decode(w),
		       ctil_imm_encode(ctil_imm_decode(w)));
		failed++;
	}
}

/* Liz's edges: the word each takes, or 0 for an integer that is a bignum */
static void edge(int64_t v, uint32_t want)
{
	uint32_t got = ctil_imm_fits(v) ? ctil_imm_encode(v) : 0;
	if (got != want || (want && ctil_imm_decode(got) != v)) {
		printf("edge %" PRId64 ": word %08" PRIX32 ", wanted %08" PRIX32 "\n", v, got, want);
		failed++;
	}
}

int main(void)
{
	uint64_t w;
	int64_t v;
	edge(-1, 0);
	edge(0, 0x80000000u);
	edge(1, 0x80000001u);
	edge(0x7FFFFFFFLL, 0xFFFFFFFFu);
	edge(0x80000000LL, 0);
	for (v = CTIL_IMM_MIN; v <= CTIL_IMM_MAX; v += 4099)
		value(v);
	value(CTIL_IMM_MAX);
	for (w = 0; w <= 0xFFFFFFFFu; w += 4099)
		word((uint32_t)w);
	word(0x80000000u);
	word(0xFFFFFFFFu);
	/* a handle is never an immediate: the word 0 (NIL) and the last handle */
	if (ctil_is_imm(0) || ctil_is_imm(0x7FFFFFFFu)) {
		printf("a handle reads as an immediate\n");
		failed++;
	}
	printf("%s: %d failures\n", failed ? "FAIL" : "ok", failed);
	return failed != 0;
}
