/* threadhz.c - the host's threads on Horizon, in a build that has them (XSPE_THREADS_HOST): src/core/sched's machine
 * lock, waits and threads (src/core/sched/hosts.lisp) over the kernel's thread, mutex and condition variable SVCs.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A mutex is a word: 0 free, else the owner's handle, with HZ_HANDLE_WAIT when the kernel has waiters for it; a
 * condition variable is a word of its own (Switchbrew "SVC", svcArbitrateLock and svcWaitProcessWideKeyAtomic). Each
 * thread has a part of the heap, its thread-local block and above it a stack of HZ_THREAD_STACK bytes, used again
 * when the thread has ended. There is no guard page under a stack.
 */
#include <string.h>

#include "horizon.h"
#include "hzstart.h"
#include "hzsys.h"

HZ_SVC(CreateThread);
HZ_SVC(StartThread);
HZ_SVC(ExitThread);
HZ_SVC(GetThreadPriority);
HZ_SVC(SetThreadCoreMask);
HZ_SVC(WaitSynchronization);
HZ_SVC(CloseHandle);
HZ_SVC(ArbitrateLock);
HZ_SVC(ArbitrateUnlock);
HZ_SVC(WaitProcessWideKeyAtomic);
HZ_SVC(SignalProcessWideKey);
HZ_SVC(GetInfo);

HZ_CONST(+handle-wait+);
HZ_CONST(+pseudo-thread+);
HZ_CONST(+pseudo-process+);
HZ_CONST(info-core-mask);
HZ_CONST(thread-max);
HZ_CONST(unit-max);

/* the who of each waiter (src/core/sched/table.lisp): a guest thread's slot, the run loop's, a unit's */
#define SCHED_WHO (HZ_THREAD_MAX + 1 + HZ_UNIT_MAX)

static __thread uint32_t self;       /* this thread's handle */
static __thread uint32_t sched_self; /* its who + 1, 0: the run loop */
static __thread uint8_t sched_held;

static uint32_t machine_lock, rec_owner;
static uint32_t machine_cond[SCHED_WHO];

static struct host_thread {
	uint32_t handle; /* 0: none */
	uint32_t who;
} threads[HZ_THREADS];
static uint8_t *stacks;
static uint64_t cores; /* the cores the process may run on */
static uint32_t pool_lock;

/* ---- the mutex and the condition variable ---- */

void hz_lock(uint32_t *m)
{
	for (;;) {
		uint32_t v = 0;
		if (__atomic_compare_exchange_n(m, &v, self, 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED))
			return;
		if (!(v & HZ_HANDLE_WAIT) &&
		    !__atomic_compare_exchange_n(m, &v, v | HZ_HANDLE_WAIT, 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED))
			continue;
		/* (the kernel checks the word again: an owner that left in between is no error) */
		hz_svc_ArbitrateLock(v & ~HZ_HANDLE_WAIT, (uintptr_t)m, self);
		if ((__atomic_load_n(m, __ATOMIC_ACQUIRE) & ~HZ_HANDLE_WAIT) == self)
			return;
	}
}

void hz_unlock(uint32_t *m)
{
	uint32_t v = self;
	if (!__atomic_compare_exchange_n(m, &v, 0, 0, __ATOMIC_RELEASE, __ATOMIC_RELAXED))
		hz_svc_ArbitrateUnlock((uintptr_t)m);
}

/* the calling thread holds M */
int hz_locked(const uint32_t *m) { return (__atomic_load_n(m, __ATOMIC_RELAXED) & ~HZ_HANDLE_WAIT) == self; }

/* M given up until KEY is signalled or NS have passed, and taken again */
static void cond_wait(uint32_t *m, uint32_t *key, int64_t ns)
{
	hz_svc_WaitProcessWideKeyAtomic((uintptr_t)m, (uintptr_t)key, self, ns);
	/* a signalled waiter comes back with the mutex; one whose time ran out does not */
	if (!hz_locked(m))
		hz_lock(m);
}

/* ---- the machine lock and the waits ---- */

void CTIL_N(host_sched_lock)(void)
{
	hz_lock(&machine_lock);
	sched_held = 1;
}

void CTIL_N(host_sched_unlock)(void)
{
	sched_held = 0;
	hz_unlock(&machine_lock);
}

uint8_t CTIL_N(host_sched_held)(void) { return sched_held; }

void CTIL_N(host_sched_wait)(uint32_t who, uint64_t usec)
{
	if (who >= SCHED_WHO)
		return;
	cond_wait(&machine_lock, &machine_cond[who],
		  usec > INT64_MAX / 1000u ? INT64_MAX : (int64_t)(usec * 1000u));
}

void CTIL_N(host_sched_signal)(uint32_t who)
{
	if (who < SCHED_WHO)
		hz_svc_SignalProcessWideKey((uintptr_t)&machine_cond[who], 1);
}

void CTIL_N(host_sched_broadcast)(void)
{
	uint32_t who;
	for (who = 0; who < SCHED_WHO; who++)
		hz_svc_SignalProcessWideKey((uintptr_t)&machine_cond[who], -1);
}

uint32_t CTIL_N(host_sched_self)(void) { return sched_self ? sched_self - 1u : HZ_THREAD_MAX; }

uint64_t CTIL_N(host_sched_usec)(void) { return hz_usec(); }

int32_t CTIL_N(host_sched_affinity)(uint64_t lo, uint64_t hi)
{
	uint64_t mask = lo & cores;
	(void)hi;
	if (!mask)
		return -1;
	return hz_svc_SetThreadCoreMask(HZ_PSEUDO_THREAD, __builtin_ctzll(mask), mask) ? -1 : 0;
}

/* ---- the threads ---- */

/* a kit with no guest threads of its own has no entry (src/core/sched, define-entry "sched_thread") */
__attribute__((weak)) void CTIL_N(sched_thread)(uint32_t slot) { (void)slot; }

static __attribute__((noreturn, noinline)) void thread_run(struct host_thread *t)
{
	CTIL_N(fpu_init)();
	CTIL_N(sched_thread)(t->who);
#ifdef CTIL_HZ_CODE_MIB
	con_counts_leave();
#endif
	hz_svc_ExitThread();
	__builtin_unreachable();
}

/* the kernel's entry: X0 the thread's place in the table. Its thread-local block first, for all else uses it */
static __attribute__((noreturn)) void thread_entry(struct host_thread *t)
{
	hz_tls_set(stacks + (size_t)(t - threads) * hz_thread_area());
	self = t->handle;
	sched_self = t->who + 1u;
	thread_run(t);
}

/* has the thread of T ended? Its handle is closed then */
static int thread_ended(struct host_thread *t, int64_t ns)
{
	int32_t index;
	if (!t->handle)
		return 1;
	if (hz_svc_WaitSynchronization(&index, (uintptr_t)&t->handle, 1, ns))
		return 0;
	hz_svc_CloseHandle(t->handle);
	t->handle = 0;
	return 1;
}

int32_t CTIL_N(host_sched_start)(uint32_t who)
{
	static uint32_t next;
	int32_t priority = 0, core, result = -1;
	uint32_t i, rc;
	uint64_t n;
	if (!stacks || who == HZ_THREAD_MAX || who >= SCHED_WHO)
		return -1;
	hz_lock(&pool_lock);
	for (i = 0; i < HZ_THREADS && !thread_ended(&threads[i], 0); i++)
		;
	if (i < HZ_THREADS && !hz_svc_GetThreadPriority(&priority, HZ_PSEUDO_THREAD)) {
		/* the threads take the process's cores in turn: a core runs one of a priority until it blocks */
		for (n = next++ % (unsigned)__builtin_popcountll(cores), core = 0;; core++)
			if (((cores >> core) & 1u) && !n--)
				break;
		threads[i].who = who;
		rc = hz_svc_CreateThread(&threads[i].handle, (uintptr_t)thread_entry, (uintptr_t)&threads[i],
					 (uintptr_t)(stacks + (size_t)(i + 1) * hz_thread_area()), priority, core);
		if (!rc)
			rc = hz_svc_StartThread(threads[i].handle);
		if (rc) {
			hz_say_result("a host thread", rc);
			if (threads[i].handle)
				hz_svc_CloseHandle(threads[i].handle);
			threads[i].handle = 0;
		} else {
			result = 0;
		}
	}
	hz_unlock(&pool_lock);
	return result;
}

/* MAIN the main thread's handle, which the mutexes name it by; AT the HZ_THREADS areas of hz_thread_area() */
void hz_threads_init(uint32_t main, uint8_t *at)
{
	self = main;
	stacks = at;
	if (hz_svc_GetInfo(&cores, HZ_INFO_CORE_MASK, HZ_PSEUDO_PROCESS, 0) || !cores)
		cores = 1;
}

/* every thread's end, waited for up to a second -> 0 when one still runs: the program cannot return to its loader */
int hz_threads_end(void)
{
	uint32_t i;
	int all = 1;
	if (sched_self)
		return 0;
	for (i = 0; i < HZ_THREADS; i++)
		all &= thread_ended(&threads[i], 1000000000);
	return all;
}

/* ---- the recompiler's: one thread makes and runs blocks ---- */

void hz_code_owner(void)
{
	uint32_t v = 0;
	if (!__atomic_compare_exchange_n(&rec_owner, &v, self, 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED) && v != self)
		CTIL_N(trap)("a second host thread runs recompiled code, which the Horizon code cache does not keep "
			     "apart yet (--deterministic or --interp)", "hz_code_owner");
}
