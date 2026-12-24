/* audhz.c - the sound of a Switch (XSPE_AUDIO_HOST=horizon_audout; docs/audio.md, "Hosts"): an audio output of
 * audout, stereo s16 at 48 kHz.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A period of the mixer's ring is a buffer of the program's memory, appended to the output when it is full and free
 * again when audout releases it. The output paces the machine: the mixer waits for room, asleep a millisecond at a
 * time. A position counts frames since the output was opened; what is played is what was appended less what audout
 * holds, a buffer at a time.
 *
 * The requests and layouts are <build>/gen/hzsys.h, from src/os/horizon/service/audio.lisp. A machine that gives its
 * sound in blocks of floats (HOST-AUDIO-BLOCK) is refused by name. Not verified on a console.
 */
#include <string.h>

#include "horizon.h"
#include "hzsys.h"
#include "hzstart.h"
#include "../common/setting.h"
#include "audhz.h"

HZ_SVC(ConnectToNamedPort);
HZ_SVC(SleepThread);
HZ_IPC(aud_sm_register, "nn::sm::detail::IUserInterface", "RegisterClient");
HZ_IPC(aud_sm_get_service, "nn::sm::detail::IUserInterface", "GetServiceHandle");
HZ_IPC(audout_open, "nn::audio::detail::IAudioOutManager", "OpenAudioOut");
HZ_IPC(audout_start, "nn::audio::detail::IAudioOut", "Start");
HZ_IPC(audout_stop, "nn::audio::detail::IAudioOut", "Stop");
HZ_IPC(audout_append, "nn::audio::detail::IAudioOut", "AppendAudioOutBuffer");
HZ_IPC(audout_released, "nn::audio::detail::IAudioOut", "GetReleasedAudioOutBuffers");
HZ_CONST(+pseudo-process+);
HZ_CONST(audout-rate);
HZ_CONST(audout-pcm-int16);
HZ_LAYOUT(audout-params);
HZ_LAYOUT(audout-buffer);

enum {
	FRAMES = 1024,          /* a period, and a buffer: 4 KiB, a page */
	BUFFERS = 4,            /* the most the mixer runs ahead: 85 ms */
	SLEEP_NS = 1000000, STALL_MS = 200
};

static struct {
	int up, stalled;
	uint32_t session;
	uint32_t held[BUFFERS];         /* the frames of a buffer that audout holds, 0: the buffer is free */
	uint32_t at;                    /* the buffer being filled, BUFFERS: none */
	uint64_t committed, holding;    /* frames appended, and of them not yet released */
} A;

static _Alignas(4096) int16_t memory[BUFFERS + 1][2 * FRAMES]; /* the last: where no buffer is to be had */
int16_t *CTIL_N(hz_block) = memory[BUFFERS];

/* take back what audout has played */
static void released(void)
{
	uint64_t tags[BUFFERS];
	uint32_t count = 0, i;
	if (hz_audout_released(A.session, tags, sizeof tags, &count))
		return;
	for (i = 0; i < count && i < BUFFERS; i++) {
		uint64_t b = tags[i] - 1; /* (a tag is the buffer's number and 1: 0 is none) */
		if (b < BUFFERS) {
			A.holding -= A.held[b];
			A.held[b] = 0;
		}
	}
}

/* one millisecond more of waiting in WAITED -> may the wait go on? */
static int wait_on(uint32_t *waited)
{
	if (++*waited > STALL_MS) {
		A.stalled = 1;
		hz_say_result("audio: the output has not moved for 200 ms: the run goes on without it", 0);
		return 0;
	}
	hz_svc_SleepThread(SLEEP_NS);
	return 1;
}

static void close_sound(void)
{
	if (A.up)
		hz_audout_stop(A.session);
	if (A.session)
		hz_session_close(A.session);
	A.up = 0;
	A.session = 0;
}

static uint32_t output_open(void)
{
	static const char sm_name[] = "sm:";
	static const char service[9] = "audout:u";
	static _Alignas(16) char name[0x100], name_out[0x100];
	uint8_t params[HZ_AUDOUT_PARAMS_BYTES] = { 0 };
	uint32_t sm = 0, manager = 0, rate = 0, channels = 0, format = 0, state = 0;
	uint32_t word = HZ_AUDOUT_RATE;
	uint16_t two = 2;
	uint32_t rc = hz_svc_ConnectToNamedPort(&sm, (uintptr_t)sm_name);
	if (!rc)
		rc = hz_aud_sm_register(sm);
	if (!rc)
		rc = hz_aud_sm_get_service(sm, service, &manager);
	if (sm)
		hz_session_close(sm);
	memcpy(params + HZ_AUDOUT_PARAMS_RATE_AT, &word, sizeof word);
	memcpy(params + HZ_AUDOUT_PARAMS_CHANNELS_AT, &two, sizeof two);
	if (!rc)
		rc = hz_audout_open(manager, params, name, sizeof name, name_out, sizeof name_out, HZ_PSEUDO_PROCESS, &rate,
				    &channels, &format, &state, &A.session);
	if (manager)
		hz_session_close(manager);
	if (!rc && (rate != HZ_AUDOUT_RATE || channels != 2 || format != HZ_AUDOUT_PCM_INT16))
		rc = HZ_RC(345, 3000); /* the kit's: an output that is not the one it writes */
	if (!rc)
		rc = hz_audout_start(A.session);
	return rc;
}

/* --audio: none, or this build's host by its name; no option is the host */
static int wanted(void)
{
	const char *host = CTIL_N(setting)("AUDIO");
	if (CTIL_N(setting)("AUDIO_OUT"))
		hz_say_result("audio: --audio-out is not on the Horizon host: no file is written", 0);
	if (!host || !strcmp(host, "horizon_audout"))
		return 1;
	if (strcmp(host, "none"))
		hz_say_result("audio: --audio names a host that this build has not: no sound", 0);
	return 0;
}

uint32_t CTIL_N(host_audio_info)(uint32_t what)
{
	switch (what) {
	case 0: return HZ_AUDOUT_RATE;
	case 1: return FRAMES * BUFFERS;
	case 2: return FRAMES;
	case 3: return 2;
	case 4: return 255;             /* no rule asked: the machine's own */
#ifndef CTIL_AUDIO_PACE_FREE
	case 6: return A.up && !A.stalled;
#endif
	default: return 0;
	}
}

uint32_t CTIL_N(host_audio_open)(uint32_t ea, uint32_t rate)
{
	uint32_t rc;
	(void)ea, (void)rate;
	if (A.up)
		return 1;
	if (!wanted())
		return 0;
	hz_closer(close_sound);
	rc = output_open();
	if (rc) {
		hz_say_result("Horizon gives no audio output", rc);
		close_sound();
		return 0;
	}
	A.at = BUFFERS;
	A.up = 1;
	return 1;
}

uint64_t CTIL_N(host_audio_played)(void)
{
	if (!A.up || A.stalled)
		return A.committed;
	released();
	return A.committed - A.holding;
}

uint64_t CTIL_N(host_audio_wait)(uint64_t frames)
{
	uint64_t given = CTIL_N(host_audio_played)();
	uint32_t waited = 0;
	while (given < frames && !A.stalled) {
		uint64_t before = given;
		if (!wait_on(&waited))
			break;
		given = CTIL_N(host_audio_played)();
		if (given != before)
			waited = 0;
	}
	return CTIL_N(host_audio_played)();
}

void CTIL_N(host_audio_begin)(uint32_t at, uint32_t frames)
{
	uint32_t i, waited = 0;
	(void)at, (void)frames;
	A.at = BUFFERS;
	while (A.up && !A.stalled) {
		released();
		for (i = 0; i < BUFFERS && A.held[i]; i++)
			;
		if (i < BUFFERS) {
			A.at = i;
			break;
		}
#ifdef CTIL_AUDIO_PACE_FREE
		break; /* no wait: the period is dropped */
#else
		if (!wait_on(&waited))
			break;
#endif
	}
	CTIL_N(hz_block) = memory[A.at];
}

uint64_t CTIL_N(host_audio_commit)(uint32_t ea, uint32_t frames, uint64_t end)
{
	(void)ea, (void)end;
	if (frames > FRAMES)
		frames = FRAMES;
	if (A.up && !A.stalled && A.at < BUFFERS && frames) {
		_Alignas(8) uint8_t buffer[HZ_AUDOUT_BUFFER_BYTES] = { 0 };
		uint64_t samples = (uintptr_t)memory[A.at], room = sizeof memory[0], bytes = (uint64_t)frames * 4, a;
		uint32_t rc;
		/* the output reads memory, not the CPU's cache */
		for (a = samples; a < samples + bytes; a += 64)
			__asm__ __volatile__("dc civac, %0" : : "r"(a) : "memory");
		__asm__ __volatile__("dsb sy" : : : "memory");
		memcpy(buffer + HZ_AUDOUT_BUFFER_SAMPLES_AT, &samples, 8);
		memcpy(buffer + HZ_AUDOUT_BUFFER_CAPACITY_AT, &room, 8);
		memcpy(buffer + HZ_AUDOUT_BUFFER_DATA_SIZE_AT, &bytes, 8);
		rc = hz_audout_append(A.session, A.at + 1, buffer, sizeof buffer);
		if (rc) {
			A.stalled = 1;
			hz_say_result("audio: the output takes no buffer: the run goes on without it", rc);
		} else {
			A.held[A.at] = frames;
			A.holding += frames;
		}
		A.at = BUFFERS;
	}
	A.committed += frames;
	return CTIL_N(host_audio_played)();
}

/* ---- the machines that give their sound in blocks of floats (src/lib/hosts.lisp, host-audio-block) ---- */

void CTIL_N(host_audio_block)(uint32_t port, uint32_t ea, uint32_t channels, uint32_t level)
{
	static int said;
	(void)port, (void)ea, (void)channels, (void)level;
	if (!said) {
		said = 1;
		hz_say_result("audio: this machine's blocks of floats are not played on the Horizon host: no sound", 0);
	}
}
void CTIL_N(host_audio_period)(uint64_t counter) { (void)counter; }

/* no sound chip */
uint32_t CTIL_N(host_synth_open)(uint32_t chip)
{
	(void)chip;
	return 0;
}
void CTIL_N(host_synth_write)(uint32_t reg, uint32_t val, uint64_t frame) { (void)reg, (void)val, (void)frame; }
uint32_t CTIL_N(host_synth_pending)(void) { return 0; }
