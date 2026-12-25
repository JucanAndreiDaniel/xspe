/* Shared by sndio and audio(4) after their nonblocking stream operations.
 * One period of staging, retained across short writes. Only wait and write sleep.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int fail_stream(struct bsd_out *o, const char *why)
{
	snprintf(o->why, sizeof o->why, "%s", why);
	o->stalled = 1;
	return -1;
}

void bsd_close(struct bsd_out *o)
{
	stream_close(o);
	free(o->buf);
	o->buf = NULL;
}

int bsd_open(struct bsd_out *o, const char *dev, unsigned fmt, unsigned rate, unsigned period, unsigned periods)
{
	memset(o, 0, sizeof *o);
	o->fd = -1;
	if (fmt > 3 || !period || period > 8192 || periods < 2 || periods > 64)
		return fail_stream(o, "invalid format or period count");
	o->fmt = fmt;
	o->bpf = fmt < 2 ? 4 : 2;
	o->frag = period * o->bpf;
	o->frags = periods;
	o->bytes = o->frag * periods;
	if (!stream_open(o, dev && *dev ? dev : NULL) || bsd_set_rate(o, rate ? rate : 48000) < 0) {
		bsd_close(o);
		return fail_stream(o, STREAM_ERROR);
	}
	o->buf = malloc(o->frag);
	if (!o->buf) {
		bsd_close(o);
		return fail_stream(o, "no memory for a period");
	}
	return 0;
}

int bsd_start(struct bsd_out *o)
{
	if (!o->started && !stream_start(o))
		return fail_stream(o, "cannot start playback");
	o->started = 1;
	return 0;
}

static void flush_period(struct bsd_out *o)
{
	while (o->pending && !o->stalled) {
		int n = stream_put(o, o->buf + o->offset, o->pending);
		if (n < 0)
			fail_stream(o, "playback write failed");
		if (n <= 0)
			break;
		o->offset += n;
		o->pending -= n;
		o->sent += n;
	}
}

int bsd_delay(struct bsd_out *o)
{
	if (o->started && !o->stalled) {
		if (!stream_poll(o, 0))
			return fail_stream(o, "playback position unavailable");
		flush_period(o);
	}
	return o->stalled ? -1 : (int)(o->sent - o->played + o->pending);
}

uint64_t bsd_taken(struct bsd_out *o, uint64_t committed)
{
	int d = bsd_delay(o);
	return d < 0 ? committed : (uint64_t)d > committed ? 0 : committed - d;
}

static int64_t milliseconds(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

uint64_t bsd_wait(struct bsd_out *o, uint64_t want, uint64_t committed, unsigned timeout)
{
	int64_t end = milliseconds() + timeout;
	uint64_t at;
	while ((at = bsd_taken(o, committed)) < want || o->pending) {
		int64_t left = end - milliseconds();
		if (o->stalled || left <= 0 || !stream_poll(o, left > INT_MAX ? INT_MAX : (int)left)) {
			fail_stream(o, "playback wait stalled");
			return committed;
		}
	}
	return at;
}

uint8_t *bsd_begin(struct bsd_out *o, unsigned n)
{
	int d = bsd_delay(o);
	if (d < 0 || n > o->frag || o->pending || (unsigned)d + n > o->bytes)
		return NULL;
	return o->buf;
}

int bsd_commit(struct bsd_out *o, unsigned n)
{
	if (o->pending || n > o->frag || bsd_start(o) < 0)
		return -1;
	o->pending = n;
	o->offset = 0;
	flush_period(o);
	return o->stalled ? -1 : 0;
}

int bsd_write(struct bsd_out *o, const void *data, size_t n)
{
	const uint8_t *p = data;
	while (n) {
		unsigned part = n > o->frag ? o->frag : (unsigned)n;
		uint64_t total = o->sent + o->pending;
		bsd_wait(o, total + part > o->bytes ? total + part - o->bytes : 0, total, 3000);
		if (o->stalled)
			return -1;
		memcpy(o->buf, p, part);
		if (bsd_commit(o, part) < 0)
			return -1;
		n -= part;
		p += part;
	}
	return 0;
}

int bsd_driver_underruns(struct bsd_out *o)
{
	return o->underruns > INT_MAX ? INT_MAX : (int)o->underruns;
}

void bsd_describe(const struct bsd_out *o, char *s, size_t n)
{
	snprintf(s, n, "%u Hz stereo, %u periods of %u frames", o->rate, o->frags, o->frag / o->bpf);
}
