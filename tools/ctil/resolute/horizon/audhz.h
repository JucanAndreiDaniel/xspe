/* audhz.h - HOST-AUDIO-STORE on a Switch (src/lib/audout.lisp, XSPE_AUDIO_HOST=horizon_audout): the mixer's frame
 * into the buffer that audhz.c began, two s16 samples, inline in the kit's C.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#ifndef CTIL_AUDHZ_H
#define CTIL_AUDHZ_H

#include <stdint.h>

#include "ctilrt.h"

/* the buffer being filled (never NULL) */
extern int16_t *CTIL_N(hz_block);

void CTIL_N(host_audio_begin)(uint32_t at, uint32_t frames);
static inline void CTIL_N(host_audio_store)(uint32_t i, int32_t l, int32_t r)
{
	int16_t *p = CTIL_N(hz_block) + 2u * i;
	p[0] = (int16_t)l;
	p[1] = (int16_t)r;
}

#endif
