/* codehz.c - the recompiler's code on Horizon (../console/concode.h), in a build that recompiles: written into heap
 * memory, and mapped as code. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Horizon lets no memory be writable and run at once, but shows one memory at two places: CreateCodeMemory takes a
 * range of the heap, and ControlCodeMemory maps it once to be written (the owner) and once to run (the slave). A block
 * is written through the one and flushed for the other; no mapping changes while a program runs. A link between blocks
 * changes data only. One thread makes and runs blocks (../console/concode.h, CON_CODE_OWN).
 *
 * A program that its loader did not tell it may call these (the config's hint of SVCs) has no code of its own, and says
 * so: --interp interprets.
 */
#include <string.h>

#include "chainrec.h"
#include "horizon.h"
#include "hzstart.h"
#include "hzsys.h"

HZ_SVC(CreateCodeMemory);
HZ_SVC(ControlCodeMemory);
HZ_SVC(CloseHandle);

HZ_CONST(perm-none);
HZ_CONST(perm-rw);
HZ_CONST(perm-rx);
HZ_CONST(+pseudo-process+);
HZ_CONST(+tls-cache-flag+);
HZ_CONST(code-map-owner);
HZ_CONST(code-map-slave);
HZ_CONST(code-unmap-owner);
HZ_CONST(code-unmap-slave);

enum {
	CON_CODE_BYTES = CTIL_HZ_CODE_MIB << 20, /* the Lisp's +code-size+ */
	CON_CODE_LINKS = 1 << 16,                /* +code-links+ with rec-small */
	CON_CODE_STUB_BYTES = 4096
};

static uint32_t code_memory;   /* the CodeMemory object's handle, 0: none yet */
static uint8_t *owner, *place; /* where the region is written, and where it runs */

static __attribute__((noreturn)) void code_fatal(const char *what, uint32_t rc)
{
	hz_say_result(what, rc);
	CTIL_N(trap)("Horizon gives no code memory (--interp interprets the guest's program)", "codehz.c");
}

/* one of the object's two places, mapped with PERM */
static uint8_t *code_map(uint32_t operation, uint32_t perm)
{
	uint64_t at = hz_place_find(HZ_CODE_HEAP);
	uint32_t rc;
	if (!at)
		code_fatal("a free range of addresses for code", 0);
	rc = hz_svc_ControlCodeMemory(code_memory, operation, at, HZ_CODE_HEAP, perm);
	if (rc)
		code_fatal("ControlCodeMemory", rc);
	return (uint8_t *)(uintptr_t)at;
}

/* may the program call SVC N? */
static int svc_hinted(unsigned n) { return (hz_svc_hint[n >> 6] >> (n & 63)) & 1u; }

static void code_init(void)
{
	uint32_t rc;
	if (place)
		return;
	if (!svc_hinted(HZ_SVCNO_CreateCodeMemory) || !svc_hinted(HZ_SVCNO_ControlCodeMemory))
		CTIL_N(trap)("the loader does not let the program make code memory (--interp interprets)", "codehz.c");
	rc = hz_svc_CreateCodeMemory(&code_memory, (uintptr_t)hz_code_source, HZ_CODE_HEAP);
	if (rc)
		code_fatal("CreateCodeMemory", rc);
	owner = code_map(HZ_CODE_MAP_OWNER, HZ_PERM_RW);
	place = code_map(HZ_CODE_MAP_SLAVE, HZ_PERM_RX);
}

/* a program that returns to its loader leaves no view behind: the loader needs its heap back */
uint32_t hz_code_end(void)
{
	uint32_t rc = 0, r;
	if (!code_memory)
		return 0;
	if (place) {
		r = hz_svc_ControlCodeMemory(code_memory, HZ_CODE_UNMAP_SLAVE, (uintptr_t)place, HZ_CODE_HEAP,
					     HZ_PERM_NONE);
		rc = r ? r : rc;
	}
	if (owner) {
		r = hz_svc_ControlCodeMemory(code_memory, HZ_CODE_UNMAP_OWNER, (uintptr_t)owner, HZ_CODE_HEAP,
					     HZ_PERM_NONE);
		rc = r ? r : rc;
	}
	r = hz_svc_CloseHandle(code_memory);
	rc = r ? r : rc;
	code_memory = 0;
	place = owner = NULL;
	return rc;
}

/* the cache line's bytes of data and of instructions (CTR_EL0) */
static void lines(uint64_t *d, uint64_t *i)
{
	uint64_t ctr;
	__asm__ __volatile__("mrs %0, ctr_el0" : "=r"(ctr));
	*d = 4u << ((ctr >> 16) & 15);
	*i = 4u << (ctr & 15);
}

/* TLS + 0x104: Horizon 14.0.0+ checks this byte on preemption and issues dsb sy if a thread is moved to another core
 * mid-maintenance (libnx source/arm/cache.s, [SWITCHBREW] "Thread Local Storage") */
static inline volatile uint8_t *tls_cache_flag(void)
{
	uint8_t *tls;
	__asm__ __volatile__("mrs %0, tpidrro_el0" : "=r"(tls));
	return (volatile uint8_t *)(tls + HZ_TLS_CACHE_FLAG);
}

static void con_code_put(uint32_t at, const uint8_t *buf, uint32_t n)
{
	uint64_t d, i, p, end;
	volatile uint8_t *cflag;
	code_init();
	lines(&d, &i);
	cflag = tls_cache_flag();
	memcpy(owner + at, buf, n);
	*cflag = 1;
	__asm__ __volatile__("" : : : "memory");
	end = (uintptr_t)owner + at + n;
	for (p = ((uintptr_t)owner + at) & ~(d - 1); p < end; p += d)
		__asm__ __volatile__("dc cvau, %0" : : "r"(p) : "memory");
	__asm__ __volatile__("dsb ish" : : : "memory");
	end = (uintptr_t)place + at + n;
	for (p = ((uintptr_t)place + at) & ~(i - 1); p < end; p += i)
		__asm__ __volatile__("ic ivau, %0" : : "r"(p) : "memory");
	__asm__ __volatile__("dsb ish\n\tisb" : : : "memory");
	*cflag = 0;
}

static uint8_t *con_code_base(void)
{
	code_init();
	return place;
}

#ifndef CTIL_ONE_THREAD
#define CON_CODE_OWN() hz_code_owner()
static uint32_t counts_mutex;
#define CON_COUNTS_LOCK() hz_lock(&counts_mutex)
#define CON_COUNTS_UNLOCK() hz_unlock(&counts_mutex)
#endif
#include "concode.h"
