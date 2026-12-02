/* state.h - tests/lower/state.lisp's test-only host function, declared before the generated C (it is
 * force-included in every file compiled, so it includes nothing: unix.c sets its feature macros first) */
#define STATE_TEST_CAT_(a, b) a##_##b
#define STATE_TEST_CAT(a, b) STATE_TEST_CAT_(a, b)
void STATE_TEST_CAT(CTIL_PREFIX, host_test_state_list)(void);
