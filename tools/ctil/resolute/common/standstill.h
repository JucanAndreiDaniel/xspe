/* standstill.h - has a run stood still for too long? The rule alone, with no clock, thread or host in it.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A host's watching thread asks every so often: SIGN is a word that changes whenever the run gets on (which word is the
 * host's to say), NOW its clock in microseconds. The time without a change counts up to two limits: CLOSE_US, when the
 * program is to end, and RESET_US, when the machine under it is to start again; 0 for a limit is none.
 * One look counts for STILL_LOOK_US at most, however late it comes: where the watching thread did not run either (a
 * console held by its system, a debugger), nobody knows that the run stood still. */
#ifndef CTIL_STANDSTILL_H
#define CTIL_STANDSTILL_H

#include <stdint.h>

#define STILL_LOOK_US 1000000u

enum { STILL_NO, STILL_CLOSE, STILL_RESET };

struct still {
	uint64_t sign, at; /* the last look's */
	uint64_t us;       /* without a change up to it */
	uint64_t longest;  /* the most there was */
};

static inline void still_begin(struct still *s, uint64_t sign, uint64_t now)
{
	s->sign = sign;
	s->at = now;
	s->us = s->longest = 0;
}

static inline int still_step(struct still *s, uint64_t sign, uint64_t now, uint64_t close_us, uint64_t reset_us)
{
	uint64_t look = now > s->at ? now - s->at : 0;
	s->at = now;
	if (sign != s->sign) {
		s->sign = sign;
		s->us = 0;
		return STILL_NO;
	}
	s->us += look > STILL_LOOK_US ? STILL_LOOK_US : look;
	if (s->us > s->longest)
		s->longest = s->us;
	if (reset_us && s->us >= reset_us)
		return STILL_RESET;
	return close_us && s->us >= close_us ? STILL_CLOSE : STILL_NO;
}

#endif
