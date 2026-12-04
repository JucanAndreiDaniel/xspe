/* ctil's value word (src/value.h): each range's ends and a stride through every range, both ways; the whole
 * round trip is ucas's proof, this checks the macros and the code agree with it where it matters most.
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
	if (ctil_tag(w) == CTIL_TAG_HANDLE || ctil_imm_decode(w) != v) {
		printf("value %" PRId64 ": word %08" PRIX32 ", back %" PRId64 "\n", v, w, ctil_imm_decode(w));
		failed++;
	}
}

static void word(uint32_t w)
{
	if (ctil_tag(w) == CTIL_TAG_HANDLE)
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
	static const int64_t ends[] = {CTIL_IMM_NEG_MIN, CTIL_IMM_NEG_MIN + 1, -1, 0, 1, CTIL_IMM_POS_MAX,
				       CTIL_IMM_HIGH_MIN, CTIL_IMM_HIGH_MAX - 1, CTIL_IMM_HIGH_MAX};
	uint64_t w;
	int64_t v;
	unsigned i;
	for (i = 0; i < sizeof ends / sizeof *ends; i++)
		value(ends[i]);
	edge(-0x40000001LL, 0);
	edge(-0x40000000LL, 0x80000000u);
	edge(-1, 0xBFFFFFFFu);
	edge(0, 0x40000000u);
	edge(0x3FFFFFFFLL, 0x7FFFFFFFu);
	edge(0x40000000LL, 0xC0000000u);
	edge(0x7FFFFFFFLL, 0xFFFFFFFFu);
	edge(0x80000000LL, 0);
	for (v = CTIL_IMM_NEG_MIN; v <= CTIL_IMM_HIGH_MAX; v += 4099)
		value(v);
	for (w = 0; w <= 0xFFFFFFFFu; w += 4099)
		word((uint32_t)w);
	word(0x40000000u);
	word(0x7FFFFFFFu);
	word(0x80000000u);
	word(0xBFFFFFFFu);
	word(0xC0000000u);
	word(0xFFFFFFFFu);
	/* the ends of what fits: one past each is out */
	if (ctil_imm_fits(CTIL_IMM_NEG_MIN - 1) || ctil_imm_fits(CTIL_IMM_HIGH_MAX + 1)) {
		printf("a value past an end fits\n");
		failed++;
	}
	printf("%s: %d failures\n", failed ? "FAIL" : "ok", failed);
	return failed != 0;
}
