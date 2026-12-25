/* pcmhost.h - the unix resolute's audio device host, chosen when the kit is built (XSPE_AUDIO_HOST,
 * cmake/switch.cmake; docs/audio.md, "Hosts"): one of oss.c, alsa.c, pulse.c, pipewire.c, tinyalsa.c or (Android)
 * android/aaudio.c is compiled, and
 * PCM(name) is its function. No pointer to a function, no switch at run time: the build has one host.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Each host gives the same functions over its own structure, whose common fields are
 *
 *   rate, fmt (a PCM_FMT_), bpf (bytes a frame), frag (a period's bytes), frags (the ring's periods), bytes (the
 *   ring's), started, stalled, underruns, why[]
 *
 * Two kinds, by where the mixer writes (the table of cmake/switch.cmake: ring or store):
 *
 * - The ring is in guest memory and the device's buffer is mapped over it (OSS: oss.h says each call's contract):
 *     map(o, at), remap(o, at), and o->mapped.
 * - The host keeps the ring (ALSA, PulseAudio, PipeWire: PCM_STORE; the switch audio-store), the device's buffers
 *   handed out a period at a time where the library chooses:
 *     begin(o, bytes)            the next period's buffer, BYTES (a period) of room, taken: snd_pcm_mmap_begin's
 *                                area, pa_stream_begin_write's memory, a dequeued pw_buffer -> its memory, where the
 *                                mixer stores the period (HOST-AUDIO-STORE, pcmput.h); NULL with no room, or when the
 *                                host cannot hand one out (said in why). It never blocks: the wait for room is
 *                                wait()'s alone (HOST-AUDIO-WAIT), which the mixer calls before it (docs/audio.md,
 *                                "Which calls block")
 *     commit(o, bytes)           that buffer handed to the device, no byte moved -> 0, or -1
 *   The ring is the device's buffer in whole periods: the bytes given back are those committed less those the
 *   device still holds.
 *
 * and the calls both have:
 *
 *   open(o, dev, fmt, rate, period, periods)    the device, configured; the ring granted
 *   set_rate(o, rate)                           the ring at another rate (KIT_AUDIO_MIX=os)
 *   start(o)
 *   taken(o, committed)                         the position poll: the bytes given back, now (no wait)
 *   wait(o, want, committed, timeout_ms)        blocks until WANT bytes are given back (docs/audio.md, "Which
 *                                               calls block")
 *   wait_fds(o, pollfd, max)                    the descriptors that wait blocks on (ALSA's poll descriptors, OSS's
 *                                               when written), for one multiplexed wait of the frame loop; 0: a
 *                                               timer (PulseAudio, PipeWire, OSS mapped)
 *   write(o, p, n)                              N bytes given, blocking (the device paces): one copy, for the
 *                                               machines not on the audio state and where no period is begun
 *   delay(o)                                    the bytes the device and its server still hold, -1
 *   driver_underruns(o), describe(o, s, n), close(o)
 *
 * The test programs (tests/audio) build a host's file alone with the same define.
 */
#ifndef XSPE_PCMHOST_H
#define XSPE_PCMHOST_H

#if defined(CTIL_AUDIO_SNDIO) || defined(CTIL_AUDIO_AUDIO4)
#include "bsdpcm.h"
#define PCM(f) bsd_##f
#ifdef CTIL_AUDIO_SNDIO
#define PCM_HOST "sndio"
#else
#define PCM_HOST "audio4"
#endif
#define PCM_WRITTEN_INTO "the playback stream"
#define PCM_STORE 1
#define PCM_DELAY_HOLDS_RING 1
typedef struct bsd_out pcm_out;
#elif defined(CTIL_AUDIO_OSS)
#include "oss.h"
#define PCM(f) oss_##f
#define PCM_HOST "oss"
#define PCM_WRITTEN_INTO "the kernel"
typedef struct oss_out pcm_out;
#elif defined(CTIL_AUDIO_ALSA)
#include "alsa.h"
#define PCM(f) alsa_##f
#define PCM_HOST "alsa"
#define PCM_WRITTEN_INTO "ALSA's buffer"
#define PCM_STORE 1
#define PCM_DELAY_HOLDS_RING 1   /* snd_pcm_delay counts ALSA's buffer, the ring */
typedef struct alsa_out pcm_out;
#elif defined(CTIL_AUDIO_PULSE)
#include "pulse.h"
#define PCM(f) pulse_##f
#define PCM_HOST "pulse"
#define PCM_WRITTEN_INTO "the server's memory"
#define PCM_STORE 1
#define PCM_DELAY_HOLDS_RING 1   /* pa_stream_get_latency counts the stream's buffer, the ring */
typedef struct pulse_out pcm_out;
#elif defined(CTIL_AUDIO_PIPEWIRE)
#include "pipewire.h"
#define PCM(f) pwo_##f
#define PCM_HOST "pipewire"
#define PCM_WRITTEN_INTO "the stream's buffer"
#define PCM_STORE 1
#define PCM_DELAY_HOLDS_RING 0   /* the graph's delay, after the queued buffers */
typedef struct pwo_out pcm_out;
#elif defined(CTIL_AUDIO_COREAUDIO)
#include "coreaud.h"
#define PCM(f) ca_##f
#define PCM_HOST "coreaudio"
#define PCM_WRITTEN_INTO "CoreAudio's ring"
#define PCM_STORE 1
#define PCM_DELAY_HOLDS_RING 1   /* ca_delay counts the ring and CoreAudio HAL hardware latency */
typedef struct ca_out pcm_out;
#elif defined(CTIL_AUDIO_TINYALSA)
#include "tinyalsa.h"
#define PCM(f) tna_##f
#define PCM_HOST "tinyalsa"
#define PCM_WRITTEN_INTO "the PCM's buffer"
typedef struct tna_out pcm_out;
#elif defined(CTIL_AUDIO_AAUDIO)
#include "aaudio.h"     /* tools/ctil/resolute/android */
#define PCM(f) aao_##f
#define PCM_HOST "aaudio"
#define PCM_WRITTEN_INTO "the stream's buffer"
typedef struct aao_out pcm_out;
#elif defined(CTIL_AUDIO_OPENSLES)
#include "opensles.h"   /* tools/ctil/resolute/android */
#define PCM(f) sles_##f
#define PCM_HOST "opensles"
#define PCM_WRITTEN_INTO "the ring itself (enqueued in place)"
typedef struct sles_out pcm_out;
#endif

#ifdef PCM_HOST
#define CTIL_AUDIO_DEVICE 1     /* a device host is in the build */
#endif

#endif
