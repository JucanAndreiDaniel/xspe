/* codelv2.c - the recompiler's code cache on LV2 (src/rec/hosts.lisp), in a build that recompiles.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * LV2 gives a program no memory that may run. The code is written into the program's own code segment, whose end the
 * linker script leaves free (lv2.ld, .codecache): PS3HEN maps every program's code segment writable as well (its
 * payload/modulespatch.c, pre_map_process_memory), and a console runs what is written there, and what is written over it
 * (system software 4.92, 2026-12-22). Without that a kit would end at its first block, by LV2's hand: LV2 says of a page
 * whether it may be written, so a kit asks at its start (lv2_code_kept) and interprets where it may not.
 *
 * Code is written where it runs. After each write it is made visible: dcbst on its lines, sync, icbi on its lines, sync,
 * isync, the last for this thread alone: the one that runs blocks here (CTIL_ONE_THREAD). A link between blocks changes
 * data only. The PC's cache, whose rules these functions keep, is unix.c's.
 */
#include "chainrec.h"
#include "lv2.h"
#include "lv2core.h"
#include "lv2parts.h" /* CTIL_LV2_CODE_MIB, the build's (cmake/lv2mem.cmake) */

enum {
	CON_CODE_BYTES = CTIL_LV2_CODE_MIB << 20, /* the Lisp's +code-size+: all of it is the blocks' (rec-full-cause counts so) */
	CON_CODE_LINKS = 1 << 16,           /* +code-links+ with rec-small */
	CON_CODE_STUB_BYTES = 4096,         /* the stubs, behind the blocks: no reset takes them */
	LINE = 128
};

/* the size of .codecache: CODE_BYTES and STUB_BYTES */
#define TEXT_OF(x) #x
#define TEXT(x) TEXT_OF(x)
__asm__(".globl lv2_code_bytes\n.set lv2_code_bytes, (" TEXT(CTIL_LV2_CODE_MIB) " << 20) + 4096\n");
_Static_assert(CON_CODE_STUB_BYTES == 4096, "lv2_code_bytes is the region and the stubs");
extern uint8_t lv2_codecache[], lv2_codecache_end[];

/* whether the system keeps the region from being written: LV2's own word for its page. A console with PS3HEN calls the code
 * writable and a program's constants not (4.92, 2026-12-23); no console without it was asked. An answer that is an error
 * is said, and counts as no. LV2_CODE_ASKED: a test asks about a constant, which every console keeps */
#ifndef LV2_CODE_ASKED
#define LV2_CODE_ASKED lv2_codecache
#endif
#define PROT_READ_ONLY 0x80000u
int lv2_code_kept(void)
{
	struct {
		uint64_t prot, right;
		uint32_t page, pad;
	} a = { 0, 0, 0, 0 };
	LV2_CALL(0, "whether code may be written", sys_memory_get_page_attribute, (uint32_t)(uintptr_t)LV2_CODE_ASKED,
		 lv2_ptr(&a));
	return (a.prot & PROT_READ_ONLY) != 0;
}

static uint8_t *con_code_base(void) { return lv2_codecache; }

/* the N bytes of BUF at region offset AT, ready to run */
static void con_code_put(uint32_t at, const uint8_t *buf, uint32_t n)
{
	uint8_t *to = lv2_codecache + at, *p;
	uint32_t i;
	for (i = 0; i < n; i++)
		to[i] = buf[i];
	for (p = to - (at % LINE); p < to + n; p += LINE)
		__asm__ __volatile__("dcbst 0,%0" : : "r"(p) : "memory");
	__asm__ __volatile__("sync" : : : "memory");
	for (p = to - (at % LINE); p < to + n; p += LINE)
		__asm__ __volatile__("icbi 0,%0" : : "r"(p) : "memory");
	__asm__ __volatile__("sync\n\tisync" : : : "memory");
	lv2_heartbeat();
}

/* Allocate the 2 MiB link-cell table lazily via sys_memory_allocate instead of static .bss to keep static PT_LOAD
 * segments compact and avoid allocating it at all when interpreting (--interp). Left for LV2 to reclaim at process
 * exit (like winlv2's allocations): freeing it in a closer could unmap link cells still referenced by recompiled code
 * on the main thread when hang-guard or another thread calls die(). */
static void *lv2_code_links_alloc(uint32_t bytes)
{
	int64_t err = 0;
	void *p = lv2_alloc(bytes, &err);
	if (!p)
		lv2_fatal("LV2 gave no memory for the recompiler's link cells", "lv2_code_links_alloc");
	return p;
}
#define CON_CODE_LINKS_ALLOC(bytes) lv2_code_links_alloc(bytes)

#include "concode.h"

uint32_t lv2_code_blocks_bytes(void) { return CON_CODE_BYTES; }

/* Shutdown-only codecache lookup for --profile: returns 2 for shared stub, 1 for block (filling BLK_AT, BLK_LEN,
 * and GUEST_PC if present in links[]), or 0 if not in the bounded block directory. */
uint32_t lv2_code_prof_lookup(uint32_t off, uint32_t *blk_at, uint32_t *blk_len, uint64_t *guest_pc)
{
	uint32_t lo = 0, hi = con_prof_blocks_n, c;
	uint64_t entry_addr;
	if (off >= CON_CODE_BYTES)
		return 2u;
	while (lo < hi) {
		uint32_t mid = lo + ((hi - lo) >> 1);
		uint32_t at = con_prof_blocks[mid].at;
		uint32_t len = con_prof_blocks[mid].len;
		if (off < at) {
			hi = mid;
		} else if (off >= at + len) {
			lo = mid + 1u;
		} else {
			*blk_at = at;
			*blk_len = len;
			*guest_pc = 0;
			entry_addr = (uint64_t)(uintptr_t)(lv2_codecache + at);
			if (links) {
				for (c = 0; c < CON_CODE_LINKS; c++) {
					if (links[c].entry == entry_addr) {
						*guest_pc = links[c].pc;
						break;
					}
				}
			}
			return 1u;
		}
	}
	return 0;
}
