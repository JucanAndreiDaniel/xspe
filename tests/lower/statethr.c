/* statethr.c - tests/lower/statethr.lisp: the PS3's save state written and read back in the test's directory */
#define _POSIX_C_SOURCE 200809L /* setenv */
#include <stdio.h>
#include <stdlib.h>

#include "unix.h"

void CTIL_N(host_test_save)(void)
{
	setenv(CTIL_ENV("LOAD_STATE"), "statethr.st", 1);
	printf("saved: %d\n", (int)CTIL_N(host_state_save)());
}

void CTIL_N(host_test_load)(void)
{
	setenv(CTIL_ENV("LOAD_STATE"), "statethr.st", 1);
	printf("loaded: %d\n", (int)CTIL_N(host_state_load)());
}
