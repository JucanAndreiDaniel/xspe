/* timerslack.c - tests/lower/timerslack.lisp: the timer slack of the calling thread, or of a thread started now */
/* SPDX-License-Identifier: GPL-3.0-or-later */
#include <pthread.h>
#include <sys/prctl.h>

#include "unix.h"

static void *slack_of_thread(void *out)
{
	*(unsigned long long *)out = (unsigned long long)prctl(PR_GET_TIMERSLACK, 0UL, 0UL, 0UL, 0UL);
	return NULL;
}

unsigned long long CTIL_N(host_test_timer_slack)(unsigned char thread)
{
	unsigned long long slack = 0;
	pthread_t t;
	if (!thread)
		return (unsigned long long)prctl(PR_GET_TIMERSLACK, 0UL, 0UL, 0UL, 0UL);
	if (pthread_create(&t, NULL, slack_of_thread, &slack) != 0)
		return 0;
	pthread_join(t, NULL);
	return slack;
}
