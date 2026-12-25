/* coreaud.c - raw macOS CoreAudio AudioUnit HAL playback (XSPE_AUDIO_HOST=coreaudio) [COREAUDIO].
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Uses kAudioUnitType_Output / kAudioUnitSubType_HALOutput with zero SDL dependency.
 * The host keeps the ring (PCM_STORE, audio-store switch): the mixer stores each period directly into
 * a contiguous slot of the SPSC ring via pcm_put_store (pcmput.h), and the CoreAudio real-time render
 * callback drains committed slots lock-free with zero allocations, zero mutexes, and zero syscalls.
 *
 * For s16le (fmt 0) and s16be (fmt 1), AUHAL's built-in stream converter takes the ring bytes directly.
 * For s8 (fmt 2) and u8 (fmt 3), AUHAL's input stream is configured as s16le and the real-time callback
 * widens 8-bit samples to s16le inline so all four AUD-FORMAT codes work on every macOS version.
 *
 * Built only with XSPE_AUDIO_HOST=coreaudio (CTIL_AUDIO_COREAUDIO) on Darwin.
 */
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE
#include "coreaud.h"
#include "darwinw.h"

#include <AudioToolbox/AudioToolbox.h>
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <limits.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifndef kAudioObjectPropertyElementMain
#define kAudioObjectPropertyElementMain 0
#endif

static const char *const ca_fmt_name[4] = { "s16le", "s16be", "s8", "u8" };

static uint64_t ca_now_us(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000u + (uint64_t)ts.tv_nsec / 1000u;
}

static void ca_sleep_us(uint64_t us)
{
	if (us < 200u)
		us = 200u;
	ctil_mach_sleep_ns(us * 1000ull);
}

static void ca_cf_to_cstr(CFStringRef ref, char *dst, size_t cap)
{
	if (!cap)
		return;
	dst[0] = '\0';
	if (ref)
		CFStringGetCString(ref, dst, (CFIndex)cap, kCFStringEncodingUTF8);
}

static int ca_device_has_output(AudioDeviceID id)
{
	AudioObjectPropertyAddress addr = {
		kAudioDevicePropertyStreamConfiguration,
		kAudioDevicePropertyScopeOutput,
		kAudioObjectPropertyElementMain
	};
	UInt32 size = 0;
	AudioBufferList *abl;
	UInt32 i, n, chans = 0;
	const size_t hdr = offsetof(AudioBufferList, mBuffers);
	if (AudioObjectGetPropertyDataSize(id, &addr, 0, NULL, &size) != noErr || (size_t)size < hdr)
		return 0;
	abl = malloc(size);
	if (!abl)
		return 0;
	if (AudioObjectGetPropertyData(id, &addr, 0, NULL, &size, abl) == noErr && (size_t)size >= hdr) {
		UInt32 max_bufs = (UInt32)(((size_t)size - hdr) / sizeof(AudioBuffer));
		n = abl->mNumberBuffers < max_bufs ? abl->mNumberBuffers : max_bufs;
		for (i = 0; i < n; i++)
			chans += abl->mBuffers[i].mNumberChannels;
	}
	free(abl);
	return chans > 0;
}

static void ca_device_string(AudioDeviceID id, AudioObjectPropertySelector sel, char *dst, size_t cap)
{
	AudioObjectPropertyAddress addr = { sel, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
	CFStringRef ref = NULL;
	UInt32 size = sizeof ref;
	dst[0] = '\0';
	if (AudioObjectGetPropertyData(id, &addr, 0, NULL, &size, &ref) == noErr && ref) {
		ca_cf_to_cstr(ref, dst, cap);
		CFRelease(ref);
	}
}

static int ca_find_device(struct ca_out *o, const char *dev, AudioDeviceID *out_id)
{
	AudioObjectPropertyAddress addr;
	UInt32 size;
	if (!dev || !*dev || !strcmp(dev, "default")) {
		AudioDeviceID def_id = kAudioObjectUnknown;
		addr.mSelector = kAudioHardwarePropertyDefaultOutputDevice;
		addr.mScope = kAudioObjectPropertyScopeGlobal;
		addr.mElement = kAudioObjectPropertyElementMain;
		size = sizeof def_id;
		if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &size, &def_id) != noErr ||
		    def_id == kAudioObjectUnknown) {
			snprintf(o->why, sizeof o->why, "CoreAudio has no default output device");
			return -1;
		}
		*out_id = def_id;
		ca_device_string(def_id, kAudioObjectPropertyName, o->dev_name, sizeof o->dev_name);
		return 0;
	}
	addr.mSelector = kAudioHardwarePropertyDevices;
	addr.mScope = kAudioObjectPropertyScopeGlobal;
	addr.mElement = kAudioObjectPropertyElementMain;
	size = 0;
	if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &addr, 0, NULL, &size) != noErr ||
	    size < sizeof(AudioDeviceID)) {
		snprintf(o->why, sizeof o->why, "CoreAudio device list unavailable");
		return -1;
	}
	{
		UInt32 count = size / sizeof(AudioDeviceID);
		AudioDeviceID *ids = malloc(size);
		UInt32 i;
		char *end = NULL;
		unsigned long want_num = strtoul(dev, &end, 10);
		int is_num = (*dev != '\0' && end && *end == '\0');
		if (!ids) {
			snprintf(o->why, sizeof o->why, "no memory for CoreAudio device list");
			return -1;
		}
		if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &size, ids) != noErr) {
			free(ids);
			snprintf(o->why, sizeof o->why, "CoreAudio device query failed");
			return -1;
		}
		count = size / sizeof(AudioDeviceID);
		for (i = 0; i < count; i++) {
			char uid[128], name[128];
			if (!ca_device_has_output(ids[i]))
				continue;
			ca_device_string(ids[i], kAudioDevicePropertyDeviceUID, uid, sizeof uid);
			ca_device_string(ids[i], kAudioObjectPropertyName, name, sizeof name);
			if (!strcmp(dev, uid) || !strcmp(dev, name) || (is_num && (AudioDeviceID)want_num == ids[i])) {
				*out_id = ids[i];
				snprintf(o->dev_name, sizeof o->dev_name, "%s", name[0] ? name : uid);
				free(ids);
				return 0;
			}
		}
		free(ids);
	}
	snprintf(o->why, sizeof o->why, "CoreAudio output device \"%s\" not found", dev);
	return -1;
}

static unsigned ca_query_u32(AudioObjectID id, AudioObjectPropertySelector sel, AudioObjectPropertyScope scope)
{
	AudioObjectPropertyAddress addr = { sel, scope, kAudioObjectPropertyElementMain };
	UInt32 val = 0, size = sizeof val;
	if (AudioObjectGetPropertyData(id, &addr, 0, NULL, &size, &val) == noErr)
		return (unsigned)val;
	return 0;
}

static unsigned ca_device_nominal_rate(AudioDeviceID id)
{
	AudioObjectPropertyAddress addr = {
		kAudioDevicePropertyNominalSampleRate,
		kAudioObjectPropertyScopeGlobal,
		kAudioObjectPropertyElementMain
	};
	Float64 sr = 0.0;
	UInt32 size = sizeof sr;
	if (AudioObjectGetPropertyData(id, &addr, 0, NULL, &size, &sr) == noErr && sr >= 8000.0 && sr <= 192000.0)
		return (unsigned)(sr + 0.5);
	return 48000u;
}

static void ca_query_hw_latency(struct ca_out *o)
{
	unsigned dev_lat = ca_query_u32(o->dev_id, kAudioDevicePropertyLatency, kAudioDevicePropertyScopeOutput);
	unsigned safety = ca_query_u32(o->dev_id, kAudioDevicePropertySafetyOffset, kAudioDevicePropertyScopeOutput);
	unsigned io_buf = ca_query_u32(o->dev_id, kAudioDevicePropertyBufferFrameSize, kAudioDevicePropertyScopeOutput);
	unsigned st_lat = 0;
	AudioObjectPropertyAddress addr = {
		kAudioDevicePropertyStreams,
		kAudioDevicePropertyScopeOutput,
		kAudioObjectPropertyElementMain
	};
	UInt32 size = 0;
	if (AudioObjectGetPropertyDataSize(o->dev_id, &addr, 0, NULL, &size) == noErr && size >= sizeof(AudioStreamID)) {
		AudioStreamID *streams = malloc(size);
		if (streams) {
			if (AudioObjectGetPropertyData(o->dev_id, &addr, 0, NULL, &size, streams) == noErr &&
			    size >= sizeof(AudioStreamID))
				st_lat = ca_query_u32(streams[0], kAudioStreamPropertyLatency,
						      kAudioObjectPropertyScopeGlobal);
			free(streams);
		}
	}
	o->io_frames = io_buf;
	o->hw_latency_frames = dev_lat + safety + st_lat + io_buf;
}

/* Real-time CoreAudio HAL render callback: strictly lock-free, allocation-free, syscall-free. */
static OSStatus ca_render(void *inRefCon, AudioUnitRenderActionFlags *ioActionFlags,
			  const AudioTimeStamp *inTimeStamp, UInt32 inBusNumber,
			  UInt32 inNumberFrames, AudioBufferList *ioData)
{
	struct ca_out *o = (struct ca_out *)inRefCon;
	uint8_t *dst;
	UInt32 dst_bytes, out_bpf, want_in_bytes, done_in = 0;
	uint64_t cons, prod;
	(void)inTimeStamp;
	(void)inBusNumber;
	if (!ioData || ioData->mNumberBuffers == 0 || !ioData->mBuffers[0].mData)
		return noErr;
	dst = (uint8_t *)ioData->mBuffers[0].mData;
	out_bpf = o->conv8 ? 4u : o->bpf;
	dst_bytes = inNumberFrames * out_bpf;
	if (dst_bytes > ioData->mBuffers[0].mDataByteSize)
		dst_bytes = ioData->mBuffers[0].mDataByteSize;
	want_in_bytes = (dst_bytes / out_bpf) * o->bpf;

	cons = atomic_load_explicit(&o->cons_idx, memory_order_relaxed);
	prod = atomic_load_explicit(&o->prod_idx, memory_order_acquire);

	while (done_in < want_in_bytes && cons < prod) {
		unsigned slot = (unsigned)(cons % o->nslots);
		uint32_t off = o->slot_off[slot];
		uint32_t len = o->slot_len[slot];
		uint32_t avail = len > off ? len - off : 0u;
		uint32_t take = want_in_bytes - done_in;
		const uint8_t *src = o->ring + (size_t)slot * o->frag + off;
		if (take > avail)
			take = avail;
		if (take > 0u) {
			if (!o->conv8) {
				memcpy(dst + done_in, src, take);
			} else {
				uint32_t k;
				int16_t *out16 = (int16_t *)(void *)(dst + (done_in * 2u));
				if (o->fmt == CA_FMT_S8) {
					for (k = 0; k < take; k++)
						out16[k] = (int16_t)((int)(int8_t)src[k] * 256);
				} else {
					for (k = 0; k < take; k++)
						out16[k] = (int16_t)(((int)src[k] - 128) * 256);
				}
			}
			off += take;
			o->slot_off[slot] = off;
			done_in += take;
		}
		if (off >= len) {
			cons++;
			atomic_store_explicit(&o->cons_idx, cons, memory_order_release);
		}
	}

	if (done_in > 0u)
		atomic_fetch_add_explicit(&o->played_bytes, done_in, memory_order_release);

	if (done_in < want_in_bytes) {
		uint32_t out_done = o->conv8 ? done_in * 2u : done_in;
		memset(dst + out_done, 0, dst_bytes - out_done);
		if (done_in == 0u && ioActionFlags)
			*ioActionFlags |= kAudioUnitRenderAction_OutputIsSilence;
		if (atomic_load_explicit(&o->active, memory_order_relaxed))
			atomic_fetch_add_explicit(&o->underruns, 1, memory_order_relaxed);
	}
	return noErr;
}

static int ca_configure_unit(struct ca_out *o, unsigned rate)
{
	AudioUnit au = (AudioUnit)o->au;
	AudioStreamBasicDescription asbd;
	AURenderCallbackStruct cb;
	UInt32 out_bpf = o->conv8 ? 4u : o->bpf;
	UInt32 bits = out_bpf == 4u ? 16u : 8u;
	AudioFormatFlags flags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
	OSStatus st;

	if (!o->conv8 && o->fmt == CA_FMT_S16BE)
		flags |= kAudioFormatFlagIsBigEndian;

	memset(&asbd, 0, sizeof asbd);
	asbd.mSampleRate = (Float64)rate;
	asbd.mFormatID = kAudioFormatLinearPCM;
	asbd.mFormatFlags = flags;
	asbd.mBytesPerPacket = out_bpf;
	asbd.mFramesPerPacket = 1u;
	asbd.mBytesPerFrame = out_bpf;
	asbd.mChannelsPerFrame = 2u;
	asbd.mBitsPerChannel = bits;

	st = AudioUnitSetProperty(au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
				  &asbd, sizeof asbd);
	if (st != noErr) {
		snprintf(o->why, sizeof o->why, "AudioUnitSetProperty(StreamFormat, %u Hz) failed (%d)",
			 rate, (int)st);
		return -1;
	}

	cb.inputProc = ca_render;
	cb.inputProcRefCon = o;
	st = AudioUnitSetProperty(au, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
				  &cb, sizeof cb);
	if (st != noErr) {
		snprintf(o->why, sizeof o->why, "AudioUnitSetProperty(SetRenderCallback) failed (%d)", (int)st);
		return -1;
	}

	st = AudioUnitInitialize(au);
	if (st != noErr) {
		snprintf(o->why, sizeof o->why, "AudioUnitInitialize failed (%d)", (int)st);
		return -1;
	}
	o->initialized = 1;
	o->rate = rate;
	ca_query_hw_latency(o);
	return 0;
}

int ca_open(struct ca_out *o, const char *dev, unsigned fmt, unsigned rate, unsigned period, unsigned periods)
{
	AudioComponentDescription desc;
	AudioComponent comp;
	AudioUnit au = NULL;
	AudioDeviceID dev_id = kAudioObjectUnknown;
	UInt32 enable_out = 1, enable_in = 0, req_buf;
	AudioObjectPropertyAddress buf_addr = {
		kAudioDevicePropertyBufferFrameSize,
		kAudioDevicePropertyScopeOutput,
		kAudioObjectPropertyElementMain
	};
	OSStatus st;

	memset(o, 0, sizeof *o);
	if (fmt > CA_FMT_U8 || !period || period > 8192u || periods < 2u || periods > 64u) {
		snprintf(o->why, sizeof o->why, "invalid format or period count");
		return -1;
	}
	snprintf(o->name, sizeof o->name, "%s", dev ? dev : "");
	o->fmt = fmt;
	o->channels = 2u;
	o->bpf = fmt >= CA_FMT_S8 ? 2u : 4u;
	o->conv8 = fmt >= CA_FMT_S8 ? 1u : 0u;
	o->frag = period * o->bpf;
	o->frags = periods;
	o->nslots = periods + 1u;
	o->bytes = o->frag * o->frags;

	if (ca_find_device(o, dev, &dev_id) != 0)
		return -1;
	o->dev_id = dev_id;
	if (!rate)
		rate = ca_device_nominal_rate(dev_id);

	/* Best-effort hardware I/O buffer size request matching the ring period. */
	req_buf = period;
	(void)AudioObjectSetPropertyData(dev_id, &buf_addr, 0, NULL, sizeof req_buf, &req_buf);

	memset(&desc, 0, sizeof desc);
	desc.componentType = kAudioUnitType_Output;
	desc.componentSubType = kAudioUnitSubType_HALOutput;
	desc.componentManufacturer = kAudioUnitManufacturer_Apple;
	comp = AudioComponentFindNext(NULL, &desc);
	if (!comp) {
		snprintf(o->why, sizeof o->why, "kAudioUnitSubType_HALOutput component not found");
		return -1;
	}
	st = AudioComponentInstanceNew(comp, &au);
	if (st != noErr || !au) {
		snprintf(o->why, sizeof o->why, "AudioComponentInstanceNew failed (%d)", (int)st);
		return -1;
	}
	o->au = au;

	/* Output-only HAL unit: disable input bus 1, enable output bus 0, bind chosen AudioDeviceID. */
	(void)AudioUnitSetProperty(au, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1,
				   &enable_in, sizeof enable_in);
	st = AudioUnitSetProperty(au, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0,
				  &enable_out, sizeof enable_out);
	if (st != noErr) {
		snprintf(o->why, sizeof o->why, "AudioUnitSetProperty(EnableIO) failed (%d)", (int)st);
		goto fail;
	}
	st = AudioUnitSetProperty(au, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
				  &dev_id, sizeof dev_id);
	if (st != noErr) {
		snprintf(o->why, sizeof o->why, "AudioUnitSetProperty(CurrentDevice) failed (%d)", (int)st);
		goto fail;
	}

	o->ring = calloc(o->nslots, o->frag);
	if (!o->ring) {
		snprintf(o->why, sizeof o->why, "no memory for CoreAudio period ring");
		goto fail;
	}

	if (ca_configure_unit(o, rate) != 0)
		goto fail;
	return 0;

fail: {
	char why[sizeof o->why];
	memcpy(why, o->why, sizeof why);
	ca_close(o);
	memcpy(o->why, why, sizeof why);
	return -1;
}
}

int ca_set_rate(struct ca_out *o, unsigned rate)
{
	int was_started;
	if (!o->au || !rate)
		return -1;
	if (rate == o->rate)
		return 0;
	was_started = o->started;
	if (was_started) {
		atomic_store_explicit(&o->active, 0, memory_order_release);
		AudioOutputUnitStop((AudioUnit)o->au);
		o->started = 0;
	}
	if (o->initialized) {
		AudioUnitUninitialize((AudioUnit)o->au);
		o->initialized = 0;
	}
	if (ca_configure_unit(o, rate) != 0)
		return -1;
	if (was_started)
		return ca_start(o);
	return 0;
}

int ca_start(struct ca_out *o)
{
	OSStatus st;
	if (!o->au || o->stalled)
		return -1;
	if (o->started)
		return 0;
	atomic_store_explicit(&o->active, 1, memory_order_release);
	st = AudioOutputUnitStart((AudioUnit)o->au);
	if (st != noErr) {
		atomic_store_explicit(&o->active, 0, memory_order_release);
		snprintf(o->why, sizeof o->why, "AudioOutputUnitStart failed (%d)", (int)st);
		o->stalled = 1;
		return -1;
	}
	o->started = 1;
	return 0;
}

/* Never blocks: hands out the next contiguous slot in the SPSC ring if room exists. */
void *ca_begin(struct ca_out *o, unsigned bytes)
{
	uint64_t comm, played, prod, cons;
	if (!o->au || !o->ring || o->stalled || o->cur_pending || bytes == 0u || bytes > o->frag)
		return NULL;
	comm = atomic_load_explicit(&o->committed_bytes, memory_order_relaxed);
	played = atomic_load_explicit(&o->played_bytes, memory_order_acquire);
	prod = atomic_load_explicit(&o->prod_idx, memory_order_relaxed);
	cons = atomic_load_explicit(&o->cons_idx, memory_order_acquire);
	if (comm - played + bytes > o->bytes || prod - cons >= o->frags)
		return NULL;
	o->cur_pending = 1;
	return o->ring + (size_t)(prod % o->nslots) * o->frag;
}

int ca_commit(struct ca_out *o, unsigned bytes)
{
	uint64_t prod;
	unsigned slot;
	if (!o->au || !o->cur_pending || bytes == 0u || bytes > o->frag)
		return -1;
	prod = atomic_load_explicit(&o->prod_idx, memory_order_relaxed);
	slot = (unsigned)(prod % o->nslots);
	o->slot_off[slot] = 0u;
	o->slot_len[slot] = bytes;
	atomic_fetch_add_explicit(&o->committed_bytes, bytes, memory_order_relaxed);
	atomic_store_explicit(&o->prod_idx, prod + 1u, memory_order_release);
	o->cur_pending = 0;
	return 0;
}

uint64_t ca_taken(struct ca_out *o, uint64_t committed)
{
	uint64_t comm, played, held;
	if (!o->au || o->stalled)
		return committed;
	comm = atomic_load_explicit(&o->committed_bytes, memory_order_relaxed);
	played = atomic_load_explicit(&o->played_bytes, memory_order_acquire);
	held = comm > played ? comm - played : 0u;
	return held > committed ? 0u : committed - held;
}

uint64_t ca_wait(struct ca_out *o, uint64_t want, uint64_t committed, unsigned timeout_ms)
{
	uint64_t at, last, since = ca_now_us();
	uint64_t period_us = (uint64_t)(o->frag / o->bpf) * 1000000ull / (o->rate ? o->rate : 48000u);
	if (!o->au)
		return committed;
	if (!o->started && ca_start(o) != 0)
		return committed;
	if (timeout_ms < 2000u)
		timeout_ms = 2000u;
	at = last = ca_taken(o, committed);
	while (at < want && !o->stalled) {
		uint64_t us = ((want - at) / o->bpf) * 1000000ull / (o->rate ? o->rate : 48000u);
		ca_sleep_us(us > period_us ? period_us : us);
		at = ca_taken(o, committed);
		if (at != last) {
			last = at;
			since = ca_now_us();
		} else if ((ca_now_us() - since) / 1000u > timeout_ms) {
			o->stalled = 1;
			snprintf(o->why, sizeof o->why, "CoreAudio HAL took nothing for %u ms", timeout_ms);
		}
	}
	return o->stalled ? committed : at;
}

int ca_write(struct ca_out *o, const void *p, size_t n)
{
	const uint8_t *b = (const uint8_t *)p;
	unsigned queued = 0;
	while (n > 0 && !o->stalled) {
		size_t c = n < o->frag ? n : o->frag;
		uint64_t since = ca_now_us();
		uint64_t period_us = (uint64_t)(o->frag / o->bpf) * 1000000ull / (o->rate ? o->rate : 48000u);
		void *d;
		c -= c % o->bpf;
		if (!c)
			break;
		while (!(d = ca_begin(o, (unsigned)c))) {
			if (o->stalled)
				return -1;
			if (!o->started && ca_start(o) != 0)
				return -1;
			if ((ca_now_us() - since) / 1000u > 4000u) {
				o->stalled = 1;
				snprintf(o->why, sizeof o->why, "CoreAudio HAL took nothing for 4000 ms");
				return -1;
			}
			ca_sleep_us(period_us / 4u);
		}
		memcpy(d, b, c);
		if (ca_commit(o, (unsigned)c) != 0)
			return -1;
		if (!o->started && ++queued >= o->frags && ca_start(o) != 0)
			return -1;
		b += c;
		n -= c;
	}
	return o->stalled ? -1 : 0;
}

int ca_delay(struct ca_out *o)
{
	uint64_t comm, played, held, total;
	if (!o->au || o->stalled)
		return -1;
	comm = atomic_load_explicit(&o->committed_bytes, memory_order_relaxed);
	played = atomic_load_explicit(&o->played_bytes, memory_order_acquire);
	held = comm > played ? comm - played : 0u;
	total = held + (uint64_t)o->hw_latency_frames * o->bpf;
	return total > (uint64_t)INT_MAX ? INT_MAX : (int)total;
}

int ca_wait_fds(struct ca_out *o, struct pollfd *p, int max)
{
	(void)o;
	(void)p;
	(void)max;
	return 0;
}

int ca_driver_underruns(struct ca_out *o)
{
	uint64_t u = atomic_load_explicit(&o->underruns, memory_order_relaxed);
	return u > (uint64_t)INT_MAX ? INT_MAX : (int)u;
}

void ca_describe(const struct ca_out *o, char *s, size_t n)
{
	snprintf(s, n, "CoreAudio HAL \"%s\": %s stereo at %u Hz, %u periods of %u frames (%.1f ms ring, io %u, hw %u frames)",
		 o->dev_name[0] ? o->dev_name : "default", ca_fmt_name[o->fmt], o->rate, o->frags,
		 o->frag / o->bpf, 1000.0 * (double)(o->bytes / o->bpf) / (o->rate ? o->rate : 48000u),
		 o->io_frames, o->hw_latency_frames);
}

void ca_close(struct ca_out *o)
{
	if (o->au) {
		AudioUnit au = (AudioUnit)o->au;
		atomic_store_explicit(&o->active, 0, memory_order_release);
		if (o->started)
			AudioOutputUnitStop(au);
		if (o->initialized) {
			AudioUnitUninitialize(au);
			o->initialized = 0;
		}
		AudioComponentInstanceDispose(au);
		o->au = NULL;
	}
	free(o->ring);
	o->ring = NULL;
	o->started = 0;
	o->cur_pending = 0;
}
#endif
