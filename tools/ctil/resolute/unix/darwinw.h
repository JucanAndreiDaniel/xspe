/* darwinw.h - primordial macOS / Darwin Mach wait and XNU __ulock_wait/__ulock_wake sync helpers.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Included by unix.c, framewait.h, and coreaud.c on Apple platforms (__APPLE__).
 * On non-Apple systems this header compiles cleanly to nothing.
 *
 * Primitives [MACH-TIME] [XNU-ULOCK]:
 *   1. mach_absolute_time() + mach_timebase_info() + mach_wait_until():
 *      high-precision kernel absolute deadline sleeps without POSIX nanosleep slack.
 *   2. __ulock_wait / __ulock_wake (XNU UL_COMPARE_AND_WAIT, ULF_WAKE_ALL, ULF_NO_ERRNO):
 *      address-based futex-equivalent in Darwin kernels (macOS 10.12+, iOS 10+), used by
 *      CBC futex syscalls, scheduler thread parking (XSPE_SYNC_HOST=ulock), and multi-object
 *      event/semaphore syncpoint waits (WAIT_ANY / atomic WAIT_ALL).
 */
#ifndef CTIL_UNIX_DARWINW_H
#define CTIL_UNIX_DARWINW_H

#if defined(__APPLE__)
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#include <mach/kern_return.h>
#include <mach/mach_time.h>

/* ---- 1. Mach absolute time & mach_wait_until [MACH-TIME] ---- */

static inline uint64_t ctil_darwin_mono_ns(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
}

static inline void ctil_mach_timebase(uint32_t *numer, uint32_t *denom)
{
	static uint64_t packed;
	uint64_t v = __atomic_load_n(&packed, __ATOMIC_ACQUIRE);
	if (v == 0u) {
		mach_timebase_info_data_t tmp;
		tmp.numer = 1u;
		tmp.denom = 1u;
		mach_timebase_info(&tmp);
		if (tmp.numer == 0u) tmp.numer = 1u;
		if (tmp.denom == 0u) tmp.denom = 1u;
		v = ((uint64_t)tmp.numer << 32) | (uint64_t)tmp.denom;
		__atomic_store_n(&packed, v, __ATOMIC_RELEASE);
	}
	*numer = (uint32_t)(v >> 32);
	*denom = (uint32_t)v;
}

static inline uint64_t ctil_mach_ns_to_abs(uint64_t ns)
{
	uint32_t numer, denom;
	ctil_mach_timebase(&numer, &denom);
	if (numer == denom)
		return ns;
#if defined(__SIZEOF_INT128__)
	return (uint64_t)(((__uint128_t)ns * denom) / numer);
#else
	return (ns / numer) * denom + ((ns % numer) * denom) / numer;
#endif
}

static inline uint64_t ctil_mach_abs_to_ns(uint64_t ticks)
{
	uint32_t numer, denom;
	ctil_mach_timebase(&numer, &denom);
	if (numer == denom)
		return ticks;
#if defined(__SIZEOF_INT128__)
	return (uint64_t)(((__uint128_t)ticks * numer) / denom);
#else
	return (ticks / denom) * numer + ((ticks % denom) * numer) / denom;
#endif
}

static inline void ctil_mach_sleep_ns(uint64_t ns)
{
	uint64_t now, ticks, target;
	if (ns == 0u)
		return;
	now = mach_absolute_time();
	ticks = ctil_mach_ns_to_abs(ns);
	if (ticks == 0u)
		ticks = 1u;
	target = now + ticks;
	while (mach_wait_until(target) == KERN_ABORTED)
		;
}

static inline void ctil_mach_wait_until_mono_ns(uint64_t deadline_mono_ns)
{
	uint64_t now = ctil_darwin_mono_ns();
	if (deadline_mono_ns > now)
		ctil_mach_sleep_ns(deadline_mono_ns - now);
}

/* ---- 2. XNU __ulock_wait / __ulock_wake [XNU-ULOCK] ---- */

/* Stable XNU bsd/sys/ulock.h ABI constants (macOS 10.12+). */
#define CTIL_UL_COMPARE_AND_WAIT 1u
#define CTIL_ULF_WAKE_ALL        0x00000100u
#define CTIL_ULF_NO_ERRNO        0x01000000u

extern int __ulock_wait(uint32_t operation, void *addr, uint64_t value, uint32_t timeout_us);
extern int __ulock_wake(uint32_t operation, void *addr, uint64_t wake_value);

/* Returns 0 on wake or value mismatch (__ulock_wait returns >= 0 both on wake and when *addr != expected),
 * -ETIMEDOUT on timeout, -EINTR on interrupt, or negative errno. With ULF_NO_ERRNO, __ulock_wait returns
 * -errno directly on failure. */
static inline int ctil_ulock_wait32(uint32_t *addr, uint32_t expected, uint32_t timeout_us)
{
	int r = __ulock_wait(CTIL_UL_COMPARE_AND_WAIT | CTIL_ULF_NO_ERRNO, addr, (uint64_t)expected, timeout_us);
	if (r >= 0)
		return 0;
	return r;
}

static inline int ctil_ulock_wake32(uint32_t *addr, int wake_all)
{
	uint32_t op = CTIL_UL_COMPARE_AND_WAIT | CTIL_ULF_NO_ERRNO | (wake_all ? CTIL_ULF_WAKE_ALL : 0u);
	int r = __ulock_wake(op, addr, 0u);
	if (r >= 0 || r == -ENOENT)
		return 0;
	return r;
}

/* ---- 3. Multi-object syncpoints backed by __ulock_wait / __ulock_wake (XSPE_SYNC_HOST=ulock) ---- */

#if defined(CTIL_SYNC_ULOCK) && defined(CTIL_DARWINW_USYNC_IMPL)

enum {
	CTIL_USYNC_SLOTS = 256,
	CTIL_USYNC_KIND_FREE = 0,
	CTIL_USYNC_KIND_EVENT = 1,
	CTIL_USYNC_KIND_SEM = 2
};

struct ctil_usync_obj {
	uint8_t kind;
	uint8_t manual;
	uint8_t closing;
	uint32_t refs;
	uint32_t count;
	uint32_t max_count;
};

struct ctil_usync_state {
	pthread_mutex_t mu;
	uint32_t seq;           /* ulock wake word bumped under mu on every state signal */
	uint32_t waiters;       /* count of threads parked on seq */
	struct ctil_usync_obj obj[CTIL_USYNC_SLOTS];
};

static struct ctil_usync_state ctil_usync = { .mu = PTHREAD_MUTEX_INITIALIZER };

static inline void ctil_usync_notify_locked(void)
{
	__atomic_add_fetch(&ctil_usync.seq, 1u, __ATOMIC_RELEASE);
	if (ctil_usync.waiters > 0u)
		(void)ctil_ulock_wake32(&ctil_usync.seq, 1);
}

static inline int ctil_usync_valid_locked(int32_t h)
{
	return h >= 0 && h < CTIL_USYNC_SLOTS &&
	       ctil_usync.obj[h].kind != CTIL_USYNC_KIND_FREE && !ctil_usync.obj[h].closing;
}

static inline void ctil_usync_release_refs_locked(const int32_t *hs, uint32_t count)
{
	uint32_t i;
	for (i = 0; i < count; i++) {
		int32_t h = hs[i];
		if (h >= 0 && h < CTIL_USYNC_SLOTS && ctil_usync.obj[h].refs > 0u) {
			ctil_usync.obj[h].refs--;
			if (ctil_usync.obj[h].refs == 0u && ctil_usync.obj[h].closing) {
				ctil_usync.obj[h].kind = CTIL_USYNC_KIND_FREE;
				ctil_usync.obj[h].count = 0u;
				ctil_usync.obj[h].closing = 0u;
			}
		}
	}
}

static inline int32_t ctil_usync_create_event(uint8_t manual, uint8_t signaled)
{
	int32_t i, out = -1;
	pthread_mutex_lock(&ctil_usync.mu);
	for (i = 0; i < CTIL_USYNC_SLOTS; i++) {
		if (ctil_usync.obj[i].kind == CTIL_USYNC_KIND_FREE && ctil_usync.obj[i].refs == 0u) {
			ctil_usync.obj[i].kind = CTIL_USYNC_KIND_EVENT;
			ctil_usync.obj[i].manual = manual ? 1u : 0u;
			ctil_usync.obj[i].closing = 0u;
			ctil_usync.obj[i].refs = 0u;
			ctil_usync.obj[i].count = signaled ? 1u : 0u;
			ctil_usync.obj[i].max_count = 1u;
			out = i;
			break;
		}
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return out;
}

static inline int32_t ctil_usync_create_sem(uint32_t count, uint32_t max_count)
{
	int32_t i, out = -1;
	if (max_count == 0u || count > max_count)
		return -1;
	pthread_mutex_lock(&ctil_usync.mu);
	for (i = 0; i < CTIL_USYNC_SLOTS; i++) {
		if (ctil_usync.obj[i].kind == CTIL_USYNC_KIND_FREE && ctil_usync.obj[i].refs == 0u) {
			ctil_usync.obj[i].kind = CTIL_USYNC_KIND_SEM;
			ctil_usync.obj[i].manual = 0u;
			ctil_usync.obj[i].closing = 0u;
			ctil_usync.obj[i].refs = 0u;
			ctil_usync.obj[i].count = count;
			ctil_usync.obj[i].max_count = max_count;
			out = i;
			break;
		}
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return out;
}

static inline int32_t ctil_usync_close(int32_t h)
{
	int32_t r = -1;
	if (h < 0 || h >= CTIL_USYNC_SLOTS)
		return -1;
	pthread_mutex_lock(&ctil_usync.mu);
	if (ctil_usync_valid_locked(h)) {
		if (ctil_usync.obj[h].refs == 0u) {
			ctil_usync.obj[h].kind = CTIL_USYNC_KIND_FREE;
			ctil_usync.obj[h].count = 0u;
		} else {
			/* Defer freeing until active waiters release their refs; wake them now. */
			ctil_usync.obj[h].closing = 1u;
			ctil_usync_notify_locked();
		}
		r = 0;
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return r;
}

static inline int32_t ctil_usync_event_set(int32_t h)
{
	int32_t r = -1;
	if (h < 0 || h >= CTIL_USYNC_SLOTS)
		return -1;
	pthread_mutex_lock(&ctil_usync.mu);
	if (ctil_usync_valid_locked(h) && ctil_usync.obj[h].kind == CTIL_USYNC_KIND_EVENT) {
		ctil_usync.obj[h].count = 1u;
		ctil_usync_notify_locked();
		r = 0;
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return r;
}

static inline int32_t ctil_usync_event_reset(int32_t h)
{
	int32_t r = -1;
	if (h < 0 || h >= CTIL_USYNC_SLOTS)
		return -1;
	pthread_mutex_lock(&ctil_usync.mu);
	if (ctil_usync_valid_locked(h) && ctil_usync.obj[h].kind == CTIL_USYNC_KIND_EVENT) {
		ctil_usync.obj[h].count = 0u;
		r = 0;
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return r;
}

static inline int32_t ctil_usync_sem_release(int32_t h, uint32_t count)
{
	int32_t r = -1;
	if (h < 0 || h >= CTIL_USYNC_SLOTS || count == 0u)
		return -1;
	pthread_mutex_lock(&ctil_usync.mu);
	if (ctil_usync_valid_locked(h) && ctil_usync.obj[h].kind == CTIL_USYNC_KIND_SEM) {
		if (ctil_usync.obj[h].max_count - ctil_usync.obj[h].count >= count) {
			ctil_usync.obj[h].count += count;
			ctil_usync_notify_locked();
			r = 0;
		}
	}
	pthread_mutex_unlock(&ctil_usync.mu);
	return r;
}

static inline int ctil_usync_ready_locked(const struct ctil_usync_obj *o)
{
	return o->kind != CTIL_USYNC_KIND_FREE && !o->closing && o->count > 0u;
}

static inline void ctil_usync_consume_locked(struct ctil_usync_obj *o)
{
	if (o->kind == CTIL_USYNC_KIND_EVENT) {
		if (!o->manual)
			o->count = 0u;
	} else if (o->kind == CTIL_USYNC_KIND_SEM && o->count > 0u) {
		o->count--;
	}
}

/* Returns ready index 0..count-1 (0 for wait_all), -1 on timeout, -2 on invalid/closed handles or wait error. */
static inline int32_t ctil_usync_wait(uint8_t wait_all, const int32_t *hs, uint32_t count, uint64_t timeout_us)
{
	uint64_t deadline_ns = 0u;
	int has_deadline = (timeout_us != 0u && timeout_us != UINT64_MAX);
	uint32_t i;
	if (!hs || count == 0u || count > 4u)
		return -2;
	if (wait_all) {
		uint32_t j;
		for (i = 0; i < count; i++)
			for (j = i + 1u; j < count; j++)
				if (hs[i] == hs[j])
					return -2;
	}
	if (has_deadline) {
		uint64_t now = ctil_darwin_mono_ns();
		uint64_t add = timeout_us > (UINT64_MAX / 1000u) ? (UINT64_MAX - now) : timeout_us * 1000u;
		deadline_ns = (add > UINT64_MAX - now) ? UINT64_MAX : now + add;
	}
	pthread_mutex_lock(&ctil_usync.mu);
	for (i = 0; i < count; i++) {
		if (!ctil_usync_valid_locked(hs[i])) {
			pthread_mutex_unlock(&ctil_usync.mu);
			return -2;
		}
	}
	for (i = 0; i < count; i++)
		ctil_usync.obj[hs[i]].refs++;

	for (;;) {
		uint32_t seq;
		for (i = 0; i < count; i++) {
			if (!ctil_usync_valid_locked(hs[i])) {
				ctil_usync_release_refs_locked(hs, count);
				pthread_mutex_unlock(&ctil_usync.mu);
				return -2;
			}
		}
		if (wait_all) {
			int all_ok = 1;
			for (i = 0; i < count; i++) {
				if (!ctil_usync_ready_locked(&ctil_usync.obj[hs[i]])) {
					all_ok = 0;
					break;
				}
			}
			if (all_ok) {
				for (i = 0; i < count; i++)
					ctil_usync_consume_locked(&ctil_usync.obj[hs[i]]);
				ctil_usync_release_refs_locked(hs, count);
				pthread_mutex_unlock(&ctil_usync.mu);
				return 0;
			}
		} else {
			for (i = 0; i < count; i++) {
				if (ctil_usync_ready_locked(&ctil_usync.obj[hs[i]])) {
					ctil_usync_consume_locked(&ctil_usync.obj[hs[i]]);
					ctil_usync_release_refs_locked(hs, count);
					pthread_mutex_unlock(&ctil_usync.mu);
					return (int32_t)i;
				}
			}
		}
		if (timeout_us == 0u) {
			ctil_usync_release_refs_locked(hs, count);
			pthread_mutex_unlock(&ctil_usync.mu);
			return -1;
		}
		seq = __atomic_load_n(&ctil_usync.seq, __ATOMIC_ACQUIRE);
		ctil_usync.waiters++;
		pthread_mutex_unlock(&ctil_usync.mu);

		{
			uint32_t wait_us = 0u;
			int r;
			if (has_deadline) {
				uint64_t now = ctil_darwin_mono_ns();
				uint64_t rem_us;
				if (now >= deadline_ns) {
					pthread_mutex_lock(&ctil_usync.mu);
					ctil_usync.waiters--;
					ctil_usync_release_refs_locked(hs, count);
					pthread_mutex_unlock(&ctil_usync.mu);
					return -1;
				}
				{
					uint64_t rem_ns = deadline_ns - now;
					rem_us = rem_ns / 1000u + (rem_ns % 1000u ? 1u : 0u);
				}
				wait_us = rem_us > UINT32_MAX ? UINT32_MAX : (uint32_t)rem_us;
				if (wait_us == 0u)
					wait_us = 1u;
			}
			r = ctil_ulock_wait32(&ctil_usync.seq, seq, wait_us);
			pthread_mutex_lock(&ctil_usync.mu);
			ctil_usync.waiters--;
			if (r < 0 && r != -EINTR && r != -ETIMEDOUT) {
				ctil_usync_release_refs_locked(hs, count);
				pthread_mutex_unlock(&ctil_usync.mu);
				return -2;
			}
			if (r == -ETIMEDOUT && has_deadline && ctil_darwin_mono_ns() >= deadline_ns) {
				ctil_usync_release_refs_locked(hs, count);
				pthread_mutex_unlock(&ctil_usync.mu);
				return -1;
			}
		}
	}
}
#endif /* CTIL_SYNC_ULOCK && CTIL_DARWINW_USYNC_IMPL */
#endif /* __APPLE__ */

#endif /* CTIL_UNIX_DARWINW_H */
