/* Exercise the production stream with a short-writing, nonblocking device.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#define _POSIX_C_SOURCE 200809L
#include "bsdpcm.h"
#undef NDEBUG
#include <assert.h>
#include <string.h>

#define STREAM_ERROR "test device refused"
static unsigned room, used;
static uint8_t sink[64];

static int stream_open(struct bsd_out *o, const char *dev)
{
	(void)o;
	return dev == NULL;
}

static void stream_close(struct bsd_out *o) { (void)o; }
static int stream_start(struct bsd_out *o) { return o->rate != 0; }

int bsd_set_rate(struct bsd_out *o, unsigned rate)
{
	o->rate = rate;
	return 0;
}

static int stream_put(struct bsd_out *o, const void *p, unsigned n)
{
	(void)o;
	if (n > room)
		n = room;
	assert(n <= sizeof sink - used);
	memcpy(sink + used, p, n);
	used += n;
	room -= n;
	return (int)n;
}

static int stream_poll(struct bsd_out *o, int ms)
{
	if (ms) {
		bsd_advance(o, o->frag);
		room = o->frag;
	}
	return 1;
}

#include "bsdstream.h"

int main(void)
{
	struct bsd_out o;
	uint8_t data[32];
	for (unsigned i = 0; i < sizeof data; i++)
		data[i] = (uint8_t)i;
	assert(bsd_open(&o, "bad", 0, 0, 4, 2) < 0);
	assert(bsd_open(&o, NULL, 0, 0, 4, 2) == 0);
	assert(o.rate == 48000 && o.frag == 16 && o.bytes == 32);
	room = 5;
	memcpy(bsd_begin(&o, 16), data, 16);
	assert(bsd_commit(&o, 16) == 0 && o.pending == 11);
	assert(!bsd_begin(&o, 16) && bsd_taken(&o, 16) == 0);
	room = 27;
	assert(bsd_write(&o, data + 16, 16) == 0);
	assert(used == sizeof data && !memcmp(sink, data, used));
	assert(!bsd_begin(&o, 16) && bsd_delay(&o) == 32);
	assert(bsd_wait(&o, 16, 32, 1000) == 16);
	o.last = UINT32_MAX - 7;
	bsd_position(&o, 4, 3);
	assert(bsd_delay(&o) == 4 && bsd_driver_underruns(&o) == 1);
	bsd_position(&o, 100, 3);
	assert(bsd_taken(&o, 32) == 32 && o.underruns == 1);
	assert(bsd_write(&o, data, 16) == 0 && bsd_delay(&o) == 16);
	assert(bsd_wait(&o, 48, 48, 0) == 48 && o.stalled);
	bsd_close(&o);
	return 0;
}
