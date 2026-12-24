/* SPDX-License-Identifier: GPL-3.0-or-later
   tests/shlib.sh: loads the shared library and says what the project saw of the system */
#include <dlfcn.h>
#include <stdio.h>

int main(void)
{
	void *h = dlopen(LIB, RTLD_NOW);
	int (*part)(void) = 0;
	if (h)
		*(void **)&part = dlsym(h, "part");
	if (!part) {
		printf("%s\n", dlerror());
		return 1;
	}
	printf("part %d\npointer %s\n%s\n", part(), POINTER == sizeof(void *) ? "right" : "wrong", SYSTEM);
	return 0;
}
