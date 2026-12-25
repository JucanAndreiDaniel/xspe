/* coreaud.h - the unix resolute's macOS CoreAudio HAL audio device (coreaud.c): an AudioUnit HAL output
 * (kAudioUnitSubType_HALOutput) fed by a lock-free SPSC period ring, each period stored inline by the mixer
 * (PCM_STORE, pcmput.h). The calls keep pcmhost.h's contracts for a host that keeps the ring.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * No Apple framework header here: tests/audio/pcm.c and non-Apple builds see only standard C99 types.
 * Prefix is ca_. [COREAUDIO]
 */
#ifndef XSPE_COREAUD_H
#define XSPE_COREAUD_H

#include <poll.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>

#define CA_FMT_S16LE 0
#define CA_FMT_S16BE 1
#define CA_FMT_S8    2
#define CA_FMT_U8    3

#define CA_MAX_SLOTS 66

struct ca_out {
	void *au;                       /* AudioUnit (AudioComponentInstance), NULL: closed */
	uint32_t dev_id;                /* AudioDeviceID */
	char name[96];                  /* requested device name/UID, "" for default */
	char dev_name[96];              /* opened CoreAudio device name */
	unsigned rate, channels, fmt, bpf;
	unsigned frag;                  /* one period in bytes (guest/mixer format) */
	unsigned frags;                 /* ring depth in periods */
	unsigned bytes;                 /* frag * frags */
	unsigned nslots;                /* frags + 1 contiguous period slots */
	unsigned conv8;                 /* 1: AUHAL input is s16le; RT callback widens s8/u8 inline */
	unsigned hw_latency_frames;     /* device + stream + safety offset latency in frames */
	unsigned io_frames;             /* device kAudioDevicePropertyBufferFrameSize */
	int started, stalled, initialized;
	int cur_pending;                /* 1 between ca_begin and ca_commit */
	uint8_t *ring;                  /* nslots * frag contiguous period memory */
	uint32_t slot_len[CA_MAX_SLOTS];
	uint32_t slot_off[CA_MAX_SLOTS];
	_Atomic uint64_t prod_idx;      /* producer slot index (monotonic) */
	_Atomic uint64_t cons_idx;      /* consumer slot index (monotonic) */
	_Atomic uint64_t committed_bytes;
	_Atomic uint64_t played_bytes;
	_Atomic int active;             /* 1 once started: dry RT callbacks count as underruns */
	_Atomic uint64_t underruns;
	char why[160];
};

int ca_open(struct ca_out *o, const char *dev, unsigned fmt, unsigned rate, unsigned period, unsigned periods);
int ca_set_rate(struct ca_out *o, unsigned rate);
void *ca_begin(struct ca_out *o, unsigned bytes);
int ca_commit(struct ca_out *o, unsigned bytes);
int ca_start(struct ca_out *o);
uint64_t ca_taken(struct ca_out *o, uint64_t committed);
uint64_t ca_wait(struct ca_out *o, uint64_t want, uint64_t committed, unsigned timeout_ms);
int ca_write(struct ca_out *o, const void *p, size_t n);
int ca_delay(struct ca_out *o);
int ca_wait_fds(struct ca_out *o, struct pollfd *p, int max);
int ca_driver_underruns(struct ca_out *o);
void ca_describe(const struct ca_out *o, char *s, size_t n);
void ca_close(struct ca_out *o);

#endif
