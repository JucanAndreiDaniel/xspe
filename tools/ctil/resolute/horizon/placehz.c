/* placehz.c - the horizon resolute: where in the address space a mapping can go.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include <string.h>

#include "horizon.h"
#include "hzsys.h"

HZ_SVC(GetInfo);
HZ_SVC(QueryMemory);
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
HZ_CONST(+pseudo-process+);


/* free addresses on each side of a mapping */
enum { PLACE_GAP = 1 << 16 };

/* a free range of BYTES that a mapping may go to, outside the heap's and the alias's regions -> its address, 0 none */
uint64_t hz_place_find(uint64_t bytes)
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
			/* (a gap on each side keeps the view apart from its neighbours) */
			uint64_t from = at + PLACE_GAP;
			/* (each region twice: past the second it can be in the first) */
			for (i = 0; i < 4; i++)
				if (from < skip[i & 1][0] + skip[i & 1][1] && from + bytes + PLACE_GAP > skip[i & 1][0])
					from = skip[i & 1][0] + skip[i & 1][1] + PLACE_GAP;
			if (from + bytes + PLACE_GAP <= next && from + bytes <= end)
				return from;
		}
		at = next;
	}
	return 0;
}
