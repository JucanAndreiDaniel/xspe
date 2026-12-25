/* standstill.c - when a run has stood still for too long (tools/ctil/resolute/common/standstill.h), on this host with a
 * clock of the test's own: a thread that looks every 50 ms, as LV2's does.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdio.h>

#include "standstill.h"

#define MS 1000ull
#define SEC 1000000ull
#define LOOK (50 * MS)

static int failed;

static void is(const char *what, uint64_t got, uint64_t want)
{
	if (got != want) {
		printf("standstill: %s: %llu, not %llu\n", what, (unsigned long long)got, (unsigned long long)want);
		failed = 1;
	}
}

/* looks for FOR_US at a run whose sign changes every STEP_US (0: never) -> the answer, and in *WHEN when it came */
static int looks(uint64_t step_us, uint64_t for_us, uint64_t close_us, uint64_t reset_us, uint64_t *when, struct still *s)
{
	const uint64_t start = 7777 * SEC; /* the clock's origin is any */
	uint64_t t;
	still_begin(s, 40, start);
	for (t = LOOK; t <= for_us; t += LOOK) {
		int r = still_step(s, 40 + (step_us ? t / step_us : 0), start + t, close_us, reset_us);
		if (r != STILL_NO) {
			*when = t;
			return r;
		}
	}
	*when = 0;
	return STILL_NO;
}

int main(void)
{
	struct still s;
	uint64_t when;
	int r;

	r = looks(16 * MS, 600 * SEC, 60 * SEC, 0, &when, &s);
	is("60 frames a second", (uint64_t)r, STILL_NO);
	/* the slowest that a console was seen to work: 2.5 s a frame */
	r = looks(2500 * MS, 600 * SEC, 60 * SEC, 0, &when, &s);
	is("a frame in 2.5 s", (uint64_t)r, STILL_NO);
	is("the longest of it", s.longest, 2450 * MS);
	r = looks(59 * SEC, 600 * SEC, 60 * SEC, 0, &when, &s);
	is("a sign just within the limit", (uint64_t)r, STILL_NO);

	r = looks(0, 600 * SEC, 60 * SEC, 0, &when, &s);
	is("no sign", (uint64_t)r, STILL_CLOSE);
	is("no sign: when", when, 60 * SEC);
	r = looks(0, 600 * SEC, 0, 0, &when, &s);
	is("both limits off", (uint64_t)r, STILL_NO);
	r = looks(0, 600 * SEC, 0, 30 * SEC, &when, &s);
	is("the console's limit alone", (uint64_t)r, STILL_RESET);
	is("the console's limit alone: when", when, 30 * SEC);
	r = looks(0, 600 * SEC, 60 * SEC, 30 * SEC, &when, &s);
	is("the console's limit comes first", (uint64_t)r, STILL_RESET);
	r = looks(0, 600 * SEC, 30 * SEC, 60 * SEC, &when, &s);
	is("the program's limit comes first", (uint64_t)r, STILL_CLOSE);
	r = looks(0, 600 * SEC, 30 * SEC, 30 * SEC, &when, &s);
	is("the same limit for both", (uint64_t)r, STILL_RESET);

	/* it worked for an hour, then no more: only the time since counts */
	still_begin(&s, 1, 0);
	is("an hour's work", (uint64_t)still_step(&s, 2, 3600 * SEC, 60 * SEC, 0), STILL_NO);
	for (when = LOOK; when < 60 * SEC; when += LOOK)
		if (still_step(&s, 2, 3600 * SEC + when, 60 * SEC, 0) != STILL_NO)
			break;
	is("then none", when, 60 * SEC);

	/* the watching thread did not run for ten minutes either: that is one look, of a second */
	still_begin(&s, 1, 0);
	is("a late look", (uint64_t)still_step(&s, 1, 600 * SEC, 60 * SEC, 0), STILL_NO);
	is("a late look: it counts for", s.us, STILL_LOOK_US);
	/* and a clock that goes back is no time at all */
	is("a clock that goes back", (uint64_t)still_step(&s, 1, 5 * SEC, 60 * SEC, 0), STILL_NO);
	is("a clock that goes back: it counts for", s.us, STILL_LOOK_US);

	if (!failed)
		puts("standstill: PASS");
	return failed;
}
