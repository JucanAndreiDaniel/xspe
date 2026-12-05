/* weak.h - tests/lower/weak.lisp's test-only lock, declared before the generated C (it is force-included
 * in every file compiled, so it includes nothing: unix.c sets its feature macros first) */
/* SPDX-License-Identifier: GPL-3.0-or-later */
#define WEAK_TEST_CAT_(a, b) a##_##b
#define WEAK_TEST_CAT(a, b) WEAK_TEST_CAT_(a, b)
void WEAK_TEST_CAT(CTIL_PREFIX, host_wk_lock)(void);
void WEAK_TEST_CAT(CTIL_PREFIX, host_wk_unlock)(void);
unsigned int WEAK_TEST_CAT(CTIL_PREFIX, host_wk_taken)(void);
