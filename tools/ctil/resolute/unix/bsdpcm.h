/* BSD playback streams. Positions and lengths are bytes throughout.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef XSPE_BSDPCM_H
#define XSPE_BSDPCM_H
#include <poll.h>
#include <stddef.h>
#include <stdint.h>

struct bsd_out {
	struct sio_hdl *hdl;
	int fd, started, stalled;
	unsigned rate, fmt, bpf, frag, frags, bytes;
	uint8_t *buf;
	unsigned offset, pending;
	uint32_t last, drops;
	uint64_t sent, played, underruns;
	char why[160];
};

/* Silence after a drain must never release a future period. */
static inline void bsd_advance(struct bsd_out *o, uint64_t bytes)
{
	uint64_t queued = o->sent - o->played;
	o->played += bytes > queued ? queued : bytes;
}

static inline void bsd_position(struct bsd_out *o, uint32_t pos, uint32_t drops)
{
	bsd_advance(o, (uint32_t)(pos - o->last));
	o->last = pos;
	if (drops != o->drops) {
		o->underruns++;
		o->drops = drops;
	}
}

int bsd_open(struct bsd_out *, const char *, unsigned, unsigned, unsigned, unsigned);
int bsd_set_rate(struct bsd_out *, unsigned);
int bsd_start(struct bsd_out *);
uint64_t bsd_taken(struct bsd_out *, uint64_t);
uint64_t bsd_wait(struct bsd_out *, uint64_t, uint64_t, unsigned);
int bsd_wait_fds(struct bsd_out *, struct pollfd *, int);
uint8_t *bsd_begin(struct bsd_out *, unsigned);
int bsd_commit(struct bsd_out *, unsigned);
int bsd_write(struct bsd_out *, const void *, size_t);
int bsd_delay(struct bsd_out *);
int bsd_driver_underruns(struct bsd_out *);
void bsd_describe(const struct bsd_out *, char *, size_t);
void bsd_close(struct bsd_out *);
#endif
