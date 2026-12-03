/* threads.c - host-test-threads for tests/rec/threads.lisp: thread I's run on
 * a host thread of its own, N at once.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include <pthread.h>
#include <stdint.h>

#include "unix.h"

void CTIL_N(rec_thread_body)(uint32_t i);

static void *thread_run(void *p)
{
	CTIL_N(rec_thread_body)((uint32_t)(uintptr_t)p);
	return 0;
}

void CTIL_N(host_test_threads)(uint32_t n)
{
	pthread_t t[8];
	uint32_t i;
	CTIL_CHECK(n <= 8, "more than 8 test threads", "CTIL_N(host_test_threads)");
	for (i = 0; i < n; i++)
		if (pthread_create(&t[i], 0, thread_run, (void *)(uintptr_t)i) != 0)
			CTIL_N(trap)("pthread_create failed", "CTIL_N(host_test_threads)");
	for (i = 0; i < n; i++)
		pthread_join(t[i], 0);
}
