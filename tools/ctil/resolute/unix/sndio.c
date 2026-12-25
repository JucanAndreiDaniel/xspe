/* sndio playback, selected only with a linkable libsndio. See sio_open(3).
 * SPDX-License-Identifier: GPL-3.0-or-later */
#define _POSIX_C_SOURCE 200809L
#include "bsdpcm.h"
#include <errno.h>
#include <sndio.h>
#include <stdio.h>

static void moved(void *arg, int frames)
{
	struct bsd_out *o = arg;
	if (frames > 0 && o->played < o->sent) {
		bsd_advance(o, (uint64_t)frames * o->bpf);
#ifndef CTIL_HAVE_SIO_ONXRUN
		/* Older libraries expose only movement. Count transitions to an empty queue. */
		if (o->played == o->sent)
			o->underruns++;
#endif
	}
}

#ifdef CTIL_HAVE_SIO_ONXRUN
static void xrun(void *arg)
{
	struct bsd_out *o = arg;
	o->underruns++;
}
#endif

#define STREAM_ERROR "sio_open or playback negotiation failed"
static int stream_open(struct bsd_out *o, const char *dev)
{
	o->hdl = sio_open(dev ? dev : SIO_DEVANY, SIO_PLAY, 1);
	return o->hdl != NULL;
}

static void stream_close(struct bsd_out *o)
{
	if (o->hdl)
		sio_close(o->hdl);
	o->hdl = NULL;
}

int bsd_set_rate(struct bsd_out *o, unsigned rate)
{
	struct sio_par p;
	sio_initpar(&p);
	p.rate = rate;
	p.pchan = 2;
	p.bps = o->bpf / 2;
	p.bits = p.bps * 8;
	p.le = o->fmt == 0;
	p.sig = o->fmt != 3;
	p.round = o->frag / o->bpf;
	p.appbufsz = o->bytes / o->bpf;
	if (o->started || !sio_setpar(o->hdl, &p) || !sio_getpar(o->hdl, &p) ||
	    p.pchan != 2 || p.bps != o->bpf / 2 || p.bits != p.bps * 8 ||
	    p.sig != (o->fmt != 3) || (p.bps == 2 && p.le != (o->fmt == 0)) ||
	    !p.rate || !p.round || p.round > 8192 || !p.bufsz || p.bufsz > 64 * p.round ||
	    (o->buf && (o->frag != p.round * o->bpf || p.bufsz > o->bytes / o->bpf))) {
		snprintf(o->why, sizeof o->why, "sndio rejected the playback format or period");
		return -1;
	}
	o->rate = p.rate;
	if (!o->buf) {
		o->frag = p.round * o->bpf;
		o->frags = (p.bufsz + p.round - 1) / p.round;
		if (o->frags < 2)
			o->frags = 2;
		o->bytes = o->frags * o->frag;
	}
	return 0;
}

static int stream_start(struct bsd_out *o)
{
	sio_onmove(o->hdl, moved, o);
#ifdef CTIL_HAVE_SIO_ONXRUN
	sio_onxrun(o->hdl, xrun, o);
#endif
	return sio_start(o->hdl);
}

int bsd_wait_fds(struct bsd_out *o, struct pollfd *p, int max)
{
	return o->started && sio_nfds(o->hdl) <= max ? sio_pollfd(o->hdl, p, POLLOUT) : 0;
}

static int stream_poll(struct bsd_out *o, int ms)
{
	struct pollfd fds[16];
	int n = bsd_wait_fds(o, fds, 16);
	if (n <= 0)
		return 0;
	if (poll(fds, (nfds_t)n, ms) < 0)
		return errno == EINTR;
	return !(sio_revents(o->hdl, fds) & (POLLHUP | POLLERR | POLLNVAL)) && !sio_eof(o->hdl);
}

static int stream_put(struct bsd_out *o, const void *p, unsigned n)
{
	int written = (int)sio_write(o->hdl, p, n);
	return sio_eof(o->hdl) ? -1 : written;
}

#include "bsdstream.h"
