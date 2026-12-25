/* codehz.c - the recompiler's code on Horizon (../console/concode.h), in a build that recompiles: written into heap
 * memory, and mapped as code. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Horizon lets no memory be writable and run at once. MapProcessCodeMemory makes a second place for heap memory and
 * takes the first away; SetProcessMemoryPermission lets the second run; UnmapProcessCodeMemory gives the bytes back to
 * the first, to be written again. The region is done so in chunks of 256 KiB, so that a block costs the chunk or two
 * it lies in. The one thread that runs blocks is the one that writes them (CTIL_ONE_THREAD), and no block is running
 * then. A link between blocks changes data only.
 *
 * The handle to the process is the loader's (the config's ProcessHandle entry); a program that a loader gave none has
 * no code of its own, and says so: --interp interprets.
 */
#include <string.h>

#include "chainrec.h"
#include "horizon.h"
#include "hzstart.h"
#include "hzsys.h"

HZ_SVC(GetInfo);
HZ_SVC(QueryMemory);
HZ_SVC(MapProcessCodeMemory);
HZ_SVC(UnmapProcessCodeMemory);
HZ_SVC(SetProcessMemoryPermission);

HZ_CONST(info-heap-base);
HZ_CONST(info-heap-size);
HZ_CONST(info-alias-base);
HZ_CONST(info-alias-size);
HZ_CONST(info-aslr-base);
HZ_CONST(info-aslr-size);
HZ_CONST(memory-info-size);
HZ_CONST(memory-info-base-at);
HZ_CONST(memory-info-size-at);
HZ_CONST(memory-info-state-at);
HZ_CONST(ms-free);
HZ_CONST(perm-rx);
HZ_CONST(+pseudo-process+);
HZ_CONST(+tls-cache-flag+);

enum {
	CON_CODE_BYTES = CTIL_HZ_CODE_MIB << 20, /* the Lisp's +code-size+ */
	CON_CODE_LINKS = 1 << 16,                /* +code-links+ with rec-small */
	CON_CODE_STUB_BYTES = 4096,
	CHUNK = HZ_CODE_CHUNK,
	CHUNKS = HZ_CODE_HEAP / HZ_CODE_CHUNK
};

static uint8_t *source;          /* the heap memory that is written */
static uint8_t *place;           /* where it runs */
static uint8_t mapped[CHUNKS];

/* a free range of BYTES that code may go to, outside the heap's and the alias's regions -> its address, 0 none */
static uint64_t place_find(uint64_t bytes)
{
	uint64_t base = 0, size = 0, skip[2][2], at, end;
	_Alignas(8) uint8_t info[HZ_MEMORY_INFO_SIZE];
	uint32_t page, i;
	if (hz_svc_GetInfo(&base, HZ_INFO_ASLR_BASE, HZ_PSEUDO_PROCESS, 0) ||
	    hz_svc_GetInfo(&size, HZ_INFO_ASLR_SIZE, HZ_PSEUDO_PROCESS, 0) ||
	    hz_svc_GetInfo(&skip[0][0], HZ_INFO_HEAP_BASE, HZ_PSEUDO_PROCESS, 0) ||
	    hz_svc_GetInfo(&skip[0][1], HZ_INFO_HEAP_SIZE, HZ_PSEUDO_PROCESS, 0) ||
	    hz_svc_GetInfo(&skip[1][0], HZ_INFO_ALIAS_BASE, HZ_PSEUDO_PROCESS, 0) ||
	    hz_svc_GetInfo(&skip[1][1], HZ_INFO_ALIAS_SIZE, HZ_PSEUDO_PROCESS, 0))
		return 0;
	for (at = base, end = base + size; at < end && end - at >= bytes;) {
		uint64_t b, n, next;
		uint32_t state;
		if (hz_svc_QueryMemory((uintptr_t)info, &page, at))
			return 0;
		memcpy(&b, info + HZ_MEMORY_INFO_BASE_AT, 8);
		memcpy(&n, info + HZ_MEMORY_INFO_SIZE_AT, 8);
		memcpy(&state, info + HZ_MEMORY_INFO_STATE_AT, 4);
		next = b + n;
		if (next <= at)
			return 0;
		if (state == HZ_MS_FREE) {
			/* (a chunk's gap on each side keeps the view apart from its neighbours) */
			uint64_t from = at + CHUNK;
			/* (each region twice: past the second it can be in the first) */
			for (i = 0; i < 4; i++)
				if (from < skip[i & 1][0] + skip[i & 1][1] && from + bytes + CHUNK > skip[i & 1][0])
					from = skip[i & 1][0] + skip[i & 1][1] + CHUNK;
			if (from + bytes + CHUNK <= next && from + bytes <= end)
				return from;
		}
		at = next;
	}
	return 0;
}

static __attribute__((noreturn)) void code_fatal(const char *what, uint32_t rc)
{
	hz_say_result(what, rc);
	CTIL_N(trap)("Horizon gives no code memory (--interp interprets the guest's program)", "codehz.c");
}

static void code_init(void)
{
	if (place)
		return;
	if (!hz_process_handle)
		CTIL_N(trap)("the loader gave no handle to the process, so no code can be made (--interp interprets)",
			     "codehz.c");
	source = hz_code_source;
	place = (uint8_t *)(uintptr_t)place_find(CHUNKS * (uint64_t)CHUNK);
	if (!place)
		CTIL_N(trap)("no free range of addresses for code (--interp interprets)", "codehz.c");
}

/* the chunk C given back to the heap -> the result */
static uint32_t chunk_unmap(uint32_t c)
{
	uint32_t rc = hz_svc_UnmapProcessCodeMemory(hz_process_handle, (uintptr_t)place + c * (uint64_t)CHUNK,
						    (uintptr_t)source + c * (uint64_t)CHUNK, CHUNK);
	if (!rc)
		mapped[c] = 0;
	return rc;
}

/* a program that returns to its loader leaves no view behind: the loader needs its heap back */
uint32_t hz_code_end(void)
{
	uint32_t c, rc = 0;
	for (c = 0; c < CHUNKS; c++)
		if (mapped[c]) {
			uint32_t r = chunk_unmap(c);
			if (r)
				rc = r;
		}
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
	uint32_t first = at / CHUNK, last = (at + (n ? n : 1) - 1) / CHUNK, c, rc;
	uint64_t d, i, p, end;
	volatile uint8_t *cflag;
	code_init();
	lines(&d, &i);
	cflag = tls_cache_flag();
	for (c = first; c <= last; c++)
		if (mapped[c] && (rc = chunk_unmap(c)) != 0)
			code_fatal("UnmapProcessCodeMemory", rc);
	memcpy(source + at, buf, n);
	*cflag = 1;
	__asm__ __volatile__("" : : : "memory");
	end = (uintptr_t)source + at + n;
	for (p = ((uintptr_t)source + at) & ~(d - 1); p < end; p += d)
		__asm__ __volatile__("dc cvau, %0" : : "r"(p) : "memory");
	__asm__ __volatile__("dsb ish" : : : "memory");
	*cflag = 0;
	for (c = first; c <= last; c++) {
		uint64_t to = (uintptr_t)place + c * (uint64_t)CHUNK;
		rc = hz_svc_MapProcessCodeMemory(hz_process_handle, to, (uintptr_t)source + c * (uint64_t)CHUNK,
						 CHUNK);
		if (rc)
			code_fatal("MapProcessCodeMemory", rc);
		mapped[c] = 1;
		rc = hz_svc_SetProcessMemoryPermission(hz_process_handle, to, CHUNK, HZ_PERM_RX);
		if (rc)
			code_fatal("SetProcessMemoryPermission", rc);
	}
	*cflag = 1;
	__asm__ __volatile__("" : : : "memory");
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

#include "concode.h"
