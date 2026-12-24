/* mainpump.h - tests/lower/mainpump.lisp's test-only host function, declared before the generated C (it is
 * force-included in every file compiled, so it includes nothing: unix.c sets its feature macros first) */
#define MAINPUMP_TEST_CAT_(a, b) a##_##b
#define MAINPUMP_TEST_CAT(a, b) MAINPUMP_TEST_CAT_(a, b)
void MAINPUMP_TEST_CAT(CTIL_PREFIX, host_test_mainpump)(void);
