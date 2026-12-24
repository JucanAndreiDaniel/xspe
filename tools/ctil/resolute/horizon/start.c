/* start.c - where the homebrew loader starts the kit: the NRO's header, the entry, the relocations, the thread's
 * storage, main and the way back. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The loader maps text, rodata, data and bss at one address and enters the first word [SWITCHBREW] ("NRO",
 * "Homebrew ABI"): x0 the loader's config entries, or 0 for a program started alone; x1 the main thread's handle, or
 * -1 with a config; x30 where the loader goes on. With x0 not 0 and x1 not -1 it is no start: the kernel hands the
 * program an exception, x0 its kind and x1 its frame. The bss is the loader's heap, with what the program before left
 * there: the entry zeroes it. Compiled with -fno-builtin and no stack protector: hz_start runs before the addresses in
 * data are right.
 */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "hzstart.h"

#define HZ_STACK_BYTES 0x100000
#define HZ_EXCEPTION_STACK_BYTES 0x4000

/* the image's first word; the rest of the header is nro.ld's, which knows the sizes */
__asm__(".pushsection .text.nro_start,\"ax\",%progbits\n"
	".global _start\n"
	"_start:\n"
	"	b hz_entry\n"
	".popsection\n");

/* an exception to hz_exception, on a stack of its own; else a start: the bss zeroed (whole pages, nro.ld) before anything is kept there; the callee's registers and the loader's stack
 * kept for the way back, then the program's own stack */
__asm__(".pushsection .text.hz_entry,\"ax\",%progbits\n"
	"hz_entry:\n"
	"	cbz x0, 2f\n"
	"	cmn x1, #1\n"
	"	b.eq 2f\n"
	"	adrp x9, hz_exception_stack\n" /* the kernel's sp has some 300 bytes below it */
	"	add x9, x9, :lo12:hz_exception_stack\n"
	"	add x9, x9, #0x4, lsl #12\n" /* HZ_EXCEPTION_STACK_BYTES */
	"	mov sp, x9\n"
	"	mov x29, #0\n"
	"	adrp x2, __nro_start\n"
	"	add x2, x2, :lo12:__nro_start\n"
	"	bl hz_exception\n"
	"2:\n"
	"	adrp x9, __bss_start\n"
	"	add x9, x9, :lo12:__bss_start\n"
	"	adrp x10, __bss_end\n"
	"	add x10, x10, :lo12:__bss_end\n"
	"1:	stp xzr, xzr, [x9], #16\n"
	"	cmp x9, x10\n"
	"	b.lo 1b\n"
	"	adrp x9, hz_back\n"
	"	add x9, x9, :lo12:hz_back\n"
	"	stp x19, x20, [x9, #0]\n"
	"	stp x21, x22, [x9, #16]\n"
	"	stp x23, x24, [x9, #32]\n"
	"	stp x25, x26, [x9, #48]\n"
	"	stp x27, x28, [x9, #64]\n"
	"	stp x29, x30, [x9, #80]\n"
	"	mov x10, sp\n"
	"	str x10, [x9, #96]\n"
	"	adrp x10, hz_stack\n"
	"	add x10, x10, :lo12:hz_stack\n"
	"	add x10, x10, #0x100, lsl #12\n" /* HZ_STACK_BYTES */
	"	mov sp, x10\n"
	"	mov x29, #0\n"
	"	adrp x2, __nro_start\n"
	"	add x2, x2, :lo12:__nro_start\n"
	"	bl hz_start\n"
	"	b hz_return\n"
	/* back to the loader with STATUS */
	".global hz_return\n"
	"hz_return:\n"
	"	adrp x9, hz_back\n"
	"	add x9, x9, :lo12:hz_back\n"
	"	ldp x19, x20, [x9, #0]\n"
	"	ldp x21, x22, [x9, #16]\n"
	"	ldp x23, x24, [x9, #32]\n"
	"	ldp x25, x26, [x9, #48]\n"
	"	ldp x27, x28, [x9, #64]\n"
	"	ldp x29, x30, [x9, #80]\n"
	"	ldr x10, [x9, #96]\n"
	"	mov sp, x10\n"
	"	ret\n"
	".popsection\n");

__attribute__((used, visibility("hidden"))) uint64_t hz_back[13];
__attribute__((used, visibility("hidden"), aligned(16))) uint8_t hz_stack[HZ_STACK_BYTES];
__attribute__((used, visibility("hidden"), aligned(16))) uint8_t hz_exception_stack[HZ_EXCEPTION_STACK_BYTES];

/* (reached without the GOT: -fdirect-access-external-data, xspe_horizon_flags. The GOT holds nothing until the loop
 * below has run, and a linker need not take each read of it away) */
extern const uint8_t __rela_start[], __rela_end[], __tdata_start[], __tdata_end[];
extern uint8_t __tls_main[];
extern const uint32_t __tbss_bytes; /* .tbss's size */

struct rela {
	uint64_t offset, info;
	int64_t addend;
};
#define R_AARCH64_NONE 0u
#define R_AARCH64_RELATIVE 1027u

size_t hz_tls_bytes(void)
{
	size_t tdata = (size_t)(__tdata_end - __tdata_start);
	return 16 + ((tdata + 15) & ~(size_t)15) + (size_t)__tbss_bytes;
}

/* AArch64's variant 1: the thread pointer 16 bytes before the first variable */
void hz_tls_set(uint8_t *block)
{
	memset(block, 0, hz_tls_bytes());
	memcpy(block + 16, __tdata_start, (size_t)(__tdata_end - __tdata_start));
	__asm__ __volatile__("msr tpidr_el0, %0" : : "r"(block));
}

__attribute__((used, visibility("hidden"))) int hz_start(const void *config, uint64_t handle, uint8_t *base)
{
	const struct rela *r;
	int other = 0;
	for (r = (const struct rela *)__rela_start; r < (const struct rela *)__rela_end; r++)
		if ((uint32_t)r->info == R_AARCH64_RELATIVE)
			*(uint64_t *)(base + r->offset) = (uint64_t)(base + r->addend);
		else if ((uint32_t)r->info != R_AARCH64_NONE)
			other = 1;
	__asm__ __volatile__("" : : : "memory"); /* from here on the addresses in data are right */
	/* (nothing here can speak: hz_main says what is wrong and ends) */
	hz_tls_set(__tls_main);
	return hz_main(config, handle, other ? "the program has a relocation that is not RELATIVE" : NULL);
}
