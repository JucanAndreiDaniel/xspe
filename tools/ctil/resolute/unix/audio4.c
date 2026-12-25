/* NetBSD audio(4) playback track. No OSS translation.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#if defined(__NetBSD__)
#include "bsdpcm.h"
#include <sys/types.h>
#include <sys/audioio.h>
#include <sys/ioctl.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>

#define STREAM_ERROR "audio(4) open or playback negotiation failed"
static int stream_open(struct bsd_out *o, const char *dev)
{
	int props;
	o->fd = open(dev ? dev : "/dev/audio", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
	return o->fd >= 0 && ioctl(o->fd, AUDIO_GETPROPS, &props) == 0 && (props & AUDIO_PROP_PLAYBACK);
}

static void stream_close(struct bsd_out *o)
{
	if (o->fd >= 0)
		close(o->fd);
	o->fd = -1;
}

int bsd_set_rate(struct bsd_out *o, unsigned rate)
{
	audio_info_t info;
	audio_offset_t pos;
	unsigned enc = o->fmt == 3 ? AUDIO_ENCODING_ULINEAR_LE :
		       o->fmt == 1 ? AUDIO_ENCODING_SLINEAR_BE : AUDIO_ENCODING_SLINEAR_LE;
	AUDIO_INITINFO(&info);
	info.mode = AUMODE_PLAY | AUMODE_PLAY_ALL;
	info.play.sample_rate = rate;
	info.play.channels = 2;
	info.play.precision = o->bpf * 4;
	info.play.encoding = enc;
	info.play.pause = 0;
	if (o->started || ioctl(o->fd, AUDIO_SETINFO, &info) < 0 ||
	    ioctl(o->fd, AUDIO_GETBUFINFO, &info) < 0 || ioctl(o->fd, AUDIO_GETOOFFS, &pos) < 0 ||
	    !info.play.sample_rate || info.play.channels != 2 ||
	    !info.blocksize || info.blocksize > 8192 * o->bpf || info.blocksize % o->bpf ||
	    (o->buf && info.blocksize > o->bytes) ||
	    info.play.precision != o->bpf * 4 || info.play.encoding != enc) {
		snprintf(o->why, sizeof o->why, "audio(4) rejected the playback format");
		return -1;
	}
	/* GETOOFFS advances in track blocks. A smaller ring can never release its first period. */
	if (!o->buf && info.blocksize > o->frag) {
		o->frag = info.blocksize;
		o->bytes = o->frags * o->frag;
	}
	o->last = pos.samples;
	o->rate = info.play.sample_rate;
	return 0;
}

static int stream_start(struct bsd_out *o)
{
	return o->fd >= 0;
}

int bsd_wait_fds(struct bsd_out *o, struct pollfd *p, int max)
{
	if (max < 1 || o->fd < 0)
		return 0;
	*p = (struct pollfd){ .fd = o->fd, .events = POLLOUT };
	return 1;
}

static int stream_poll(struct bsd_out *o, int ms)
{
	audio_offset_t pos;
	int drops = 0;
	if (ms) {
		struct pollfd p;
		/* A writable track can still have queued samples. Recheck its clock after a millisecond. */
		if (!bsd_wait_fds(o, &p, 1))
			return 0;
		if (poll(&p, o->pending ? 1 : 0, o->pending ? ms : 1) < 0)
			return errno == EINTR;
	}
	if (ioctl(o->fd, AUDIO_GETOOFFS, &pos) < 0 || ioctl(o->fd, AUDIO_PERROR, &drops) < 0)
		return 0;
	/* Despite its name, samples counts bytes, modulo 2^32. PERROR counts dropped bytes. */
	bsd_position(o, pos.samples, (uint32_t)drops);
	return 1;
}

static int stream_put(struct bsd_out *o, const void *p, unsigned n)
{
	ssize_t r = write(o->fd, p, n);
	return r < 0 && (errno == EINTR || errno == EAGAIN) ? 0 : (int)r;
}

#include "bsdstream.h"
#endif
