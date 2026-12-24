/* hzrt.c - the C library functions of the horizon resolute: memcpy and memset, and sqrt and fma, one instruction
 * each. The rest is ../common/plainc.h's. No libc and no compiler-rt is linked.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiled with -fno-builtin, else the compiler makes a call of memset out of memset's loop.
 */
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#define PLAINC_NO_LOG /* log2, exp2, scalbn, ldexp and powf are hzmath.c's */
#define CTIL_UDIVTI3
#include "plainc.h"

struct __attribute__((packed, may_alias)) u128 {
	uint64_t a, b;
};

/* upward, each 16 bytes read before they are written: memmove takes it for a move down over an overlap */
void *memcpy(void *restrict d, const void *restrict s, size_t n)
{
	uint8_t *a = d;
	const uint8_t *b = s;
	for (; n >= 16; n -= 16, a += 16, b += 16)
		*(struct u128 *)a = *(const struct u128 *)b;
	while (n--)
		*a++ = *b++;
	return d;
}

void *memset(void *d, int c, size_t n)
{
	uint8_t *a = d;
	uint64_t v = 0x0101010101010101ull * (uint8_t)c;
	for (; n >= 16; n -= 16, a += 16)
		*(struct u128 *)a = (struct u128){ v, v };
	while (n--)
		*a++ = (uint8_t)c;
	return d;
}

double sqrt(double x)
{
	double r;
	__asm__("fsqrt %d0, %d1" : "=w"(r) : "w"(x));
	return r;
}
float sqrtf(float x)
{
	float r;
	__asm__("fsqrt %s0, %s1" : "=w"(r) : "w"(x));
	return r;
}
double fma(double x, double y, double z)
{
	double r;
	__asm__("fmadd %d0, %d1, %d2, %d3" : "=w"(r) : "w"(x), "w"(y), "w"(z));
	return r;
}
float fmaf(float x, float y, float z)
{
	float r;
	__asm__("fmadd %s0, %s1, %s2, %s3" : "=w"(r) : "w"(x), "w"(y), "w"(z));
	return r;
}
