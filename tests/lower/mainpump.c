/* mainpump.c - tests/lower/mainpump.lisp: host_sched_wait on the main thread, compiled with CTIL_MAIN_PUMP as on macOS */
#define _POSIX_C_SOURCE 200809L
#include <pthread.h>
#include <stdio.h>
#include <time.h>

#include "unix.h"

void CTIL_N(host_sched_lock)(void);
void CTIL_N(host_sched_unlock)(void);
uint8_t CTIL_N(host_sched_held)(void);
void CTIL_N(host_sched_wait)(uint32_t who, uint64_t usec);
void CTIL_N(host_sched_signal)(uint32_t who);
uint64_t CTIL_N(host_sched_usec)(void);
void CTIL_N(host_main_pump)(void);

enum { MAIN = 0, OTHER = 1 }; /* who waits */

static int pumps, pumping, came, came_in_pump, held_in_pump;
static uint64_t called, waited;

static void pump_sleep(void)
{
	const struct timespec ms = {0, 1000000};
	nanosleep(&ms, NULL);
}

/* what winsdl.c does on macOS: here the pump lasts until the other thread has had the machine lock, 5 s at most */
void CTIL_N(host_main_pump)(void)
{
	int i;
	if (pumps++)
		return;
	waited = CTIL_N(host_sched_usec)() - called;
	held_in_pump = CTIL_N(host_sched_held)();
	__atomic_store_n(&pumping, 1, __ATOMIC_RELEASE);
	for (i = 0; i < 5000 && !__atomic_load_n(&came, __ATOMIC_ACQUIRE); i++)
		pump_sleep();
	came_in_pump = __atomic_load_n(&came, __ATOMIC_ACQUIRE);
}

/* what the main thread waits for comes while it pumps */
static void *other(void *arg)
{
	while (!__atomic_load_n(&pumping, __ATOMIC_ACQUIRE))
		pump_sleep();
	CTIL_N(host_sched_lock)();
	__atomic_store_n(&came, 1, __ATOMIC_RELEASE);
	CTIL_N(host_sched_signal)(MAIN);
	CTIL_N(host_sched_unlock)();
	return arg;
}

static void *other_waits(void *arg)
{
	CTIL_N(host_sched_lock)();
	CTIL_N(host_sched_wait)(OTHER, 1000);
	CTIL_N(host_sched_unlock)();
	return arg;
}

void CTIL_N(host_test_mainpump)(void)
{
	pthread_t t;
	int waits = 0;
	pthread_create(&t, NULL, other, NULL);
	CTIL_N(host_sched_lock)();
	called = CTIL_N(host_sched_usec)();
	/* a wait with no limit, and nobody signals before the pump */
	while (!__atomic_load_n(&came, __ATOMIC_ACQUIRE)) {
		CTIL_N(host_sched_wait)(MAIN, 0);
		waits++;
	}
	printf("the main thread pumps after its wait: %s\n", waited >= 10000 ? "yes" : "no, before it");
	printf("another thread has the machine lock during the pump: %s\n", came_in_pump ? "yes" : "no");
	printf("the lock is noted as held: in the pump %d, after the wait %d\n", held_in_pump, CTIL_N(host_sched_held)());
	printf("the signal that came in the pump is seen after %d wait\n", waits);
	CTIL_N(host_sched_unlock)();
	pthread_join(t, NULL);
	waits = pumps;
	pthread_create(&t, NULL, other_waits, NULL);
	pthread_join(t, NULL);
	printf("another thread's wait pumps %d times\n", pumps - waits);
}
