/* hzipc.h - the parts of an IPC message that a kit writes, by the fields of src/os/horizon/ipc/wire.lisp. hzsys.h,
 * which tools/horizon/hzgen.lisp makes, includes it after their HZ_WIRE_* macros.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#ifndef CTIL_HZIPC_H
#define CTIL_HZIPC_H

#include <stdint.h>
#include <string.h>

/* what tools/horizon/hzgen.lisp reads at the start of a line: nothing for C */
#define HZ_SVC(name) _Static_assert(1, "asked")
#define HZ_IPC(name, interface, command) _Static_assert(1, "asked")
#define HZ_CONST(name) _Static_assert(1, "asked")
#define HZ_LAYOUT(name) _Static_assert(1, "asked")
#define HZ_STRING(name) _Static_assert(1, "asked")
#define HZ_PADMAP(name) _Static_assert(1, "asked")

/* the field NAME holding V, at its place; the field NAME of the word W */
#define HZ_PUT(name, v) \
	(((uint32_t)(v) & (uint32_t)((1ull << HZ_WIRE_##name##_BITS) - 1)) << HZ_WIRE_##name##_AT)
#define HZ_GET(name, w) \
	(((uint32_t)(w) >> HZ_WIRE_##name##_AT) & (uint32_t)((1ull << HZ_WIRE_##name##_BITS) - 1))

/* the result of MODULE with DESCRIPTION, as Horizon packs one */
#define HZ_RC(module, description) ((uint32_t)(module) | (uint32_t)(description) << 9)

/* the thread's message buffer: the start of its local storage region, cleared */
static inline uint32_t *hz_message(void)
{
	uint32_t *m;
	__asm__ __volatile__("mrs %0, tpidrro_el0" : "=r"(m));
	memset(m, 0, HZ_MESSAGE_BYTES);
	return m;
}

/* an X descriptor: the buffer P of N bytes, sent to the server's receive entry INDEX */
static inline void hz_desc_x(uint32_t *d, uint32_t index, const void *p, uint64_t n)
{
	uint64_t a = (uintptr_t)p;
	d[0] = HZ_PUT(X_INDEX_LOW, index) | HZ_PUT(X_INDEX_HIGH, index >> HZ_WIRE_X_INDEX_LOW_BITS) |
	       HZ_PUT(X_ADDR32, a >> 32) | HZ_PUT(X_ADDR36, a >> 36) | HZ_PUT(X_SIZE, n);
	d[1] = (uint32_t)a;
}

/* an A or B descriptor: the buffer P of N bytes, mapped with FLAGS */
static inline void hz_desc_map(uint32_t *d, const void *p, uint64_t n, uint32_t flags)
{
	uint64_t a = (uintptr_t)p;
	d[0] = (uint32_t)n;
	d[1] = (uint32_t)a;
	d[2] = HZ_PUT(MAP_FLAGS, flags) | HZ_PUT(MAP_ADDR36, a >> 36) | HZ_PUT(MAP_SIZE32, n >> 32) |
	       HZ_PUT(MAP_ADDR32, a >> 32);
}

/* the CMIF header of a request: its magic, version 0, the command and no token */
static inline void hz_cmif(uint32_t *d, uint32_t command)
{
	d[0] = HZ_SFCI;
	d[2] = command;
}

/* what a reply gave */
struct hz_reply {
	uint32_t copy[8], move[8]; /* handles */
	const uint8_t *data;       /* after the CMIF header */
};

#endif
