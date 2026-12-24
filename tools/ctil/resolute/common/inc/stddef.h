/* stddef.h - C99 7.17 for a freestanding resolute, in the compiler's own types. A compiler need not bring it: FreeBSD's
 * clang has only its vector headers and leaves the rest to /usr/include, which is the building machine's.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef CTIL_INC_STDDEF_H
#define CTIL_INC_STDDEF_H

typedef __PTRDIFF_TYPE__ ptrdiff_t;
typedef __SIZE_TYPE__ size_t;
typedef __WCHAR_TYPE__ wchar_t;

#define NULL ((void *)0)
#define offsetof(t, m) __builtin_offsetof(t, m)

#endif
