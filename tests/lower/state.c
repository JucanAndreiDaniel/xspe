/* state.c - tests/lower/state.lisp: each global of the state table (define-state), its name and size */
#include <stdio.h>

#include "unix.h"

extern const struct ctil_state_var CTIL_N(state)[];

void CTIL_N(host_test_state_list)(void)
{
	const struct ctil_state_var *v;
	for (v = CTIL_N(state); v->name; v++)
		printf("state %s %zu\n", v->name, v->size);
}
