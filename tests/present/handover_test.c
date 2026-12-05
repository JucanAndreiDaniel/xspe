/* handover_test.c - the frame's hand-over to the display's thread (tools/ctil/resolute/vulkan/handover.h).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A thread stands for the display's: it takes a frame and then waits at a gate, as the real one waits for a
 * vertical blank. While it is held there, the frame's thread puts three more frames: each put must return with
 * the display's thread still at the gate (a put never waits for the display), and the three must be one take.
 * Then the hand-over stops and the thread ends. No clock: the gate and the counts say it all. */
#include <stdio.h>

#include "handover.h"

static struct handover hand;
static pthread_mutex_t gate_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t gate_moved = PTHREAD_COND_INITIALIZER;
static int at_gate, gate_open;
static unsigned long shows, frames_shown, last_take;

static void *display(void *arg)
{
	unsigned long n;
	(void)arg;
	while ((n = handover_take(&hand)) != 0) {
		pthread_mutex_lock(&gate_lock);
		shows++;
		frames_shown += n;
		last_take = n;
		at_gate = 1;
		pthread_cond_broadcast(&gate_moved);
		while (!gate_open)
			pthread_cond_wait(&gate_moved, &gate_lock);
		gate_open = 0;
		at_gate = 0;
		pthread_mutex_unlock(&gate_lock);
	}
	return NULL;
}

/* wait until the display's thread has come to the gate N times and is at it */
static void wait_shows(unsigned long n)
{
	pthread_mutex_lock(&gate_lock);
	while (shows < n || !at_gate)
		pthread_cond_wait(&gate_moved, &gate_lock);
	pthread_mutex_unlock(&gate_lock);
}

static void open_gate(void)
{
	pthread_mutex_lock(&gate_lock);
	gate_open = 1;
	pthread_cond_broadcast(&gate_moved);
	pthread_mutex_unlock(&gate_lock);
}

static int still_at_gate(void)
{
	int a;
	pthread_mutex_lock(&gate_lock);
	a = at_gate;
	pthread_mutex_unlock(&gate_lock);
	return a;
}

int main(void)
{
	pthread_t t;
	int i, failed = 0;
	handover_init(&hand);
	pthread_create(&t, NULL, display, NULL);
	handover_put(&hand);
	wait_shows(1);
	for (i = 0; i < 3; i++) {
		handover_put(&hand);
		if (!still_at_gate()) {
			printf("put %d returned after the display's thread left the gate: it waited for the display\n", i + 2);
			failed = 1;
		}
	}
	printf("puts made while the display waited: 3, the display's thread still waiting: %d\n", still_at_gate());
	open_gate();
	wait_shows(2);
	printf("shows %lu, frames they stand for %lu, the last show's %lu\n", shows, frames_shown, last_take);
	if (shows != 2 || frames_shown != 4 || last_take != 3)
		failed = 1;
	handover_stop(&hand);
	open_gate();
	pthread_join(t, NULL);
	printf("stopped: a take gives %lu, stopped says %d\n", handover_take(&hand), handover_stopped(&hand));
	if (handover_take(&hand) != 0 || !handover_stopped(&hand))
		failed = 1;
	handover_destroy(&hand);
	printf(failed ? "FAILED\n" : "ok\n");
	return failed;
}
