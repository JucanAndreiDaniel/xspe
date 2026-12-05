/* timerslack.h - tests/lower/timerslack.lisp's test-only host function, declared before the generated C (it is
 * force-included in every file compiled, so it includes nothing: unix.c sets its feature macros first) */
/* SPDX-License-Identifier: GPL-3.0-or-later */
#define SLACK_TEST_CAT_(a, b) a##_##b
#define SLACK_TEST_CAT(a, b) SLACK_TEST_CAT_(a, b)
unsigned long long SLACK_TEST_CAT(CTIL_PREFIX, host_test_timer_slack)(unsigned char thread);
