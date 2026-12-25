/* run.c - a program of two files for try_run: status WHAT; with 9 it does not compile.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdio.h>

#if WHAT == 9
#error "said by run.c"
#endif

extern int part(int what);

int main(void)
{
	printf("part gives %d", part(WHAT));
	return WHAT;
}
