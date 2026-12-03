/* statefs.h - tests/lower/statefs.lisp's test-only host function, declared before the generated C (it is
 * force-included in every file compiled, so it includes nothing: unix.c sets its feature macros first) */
#define STATEFS_TEST_CAT_(a, b) a##_##b
#define STATEFS_TEST_CAT(a, b) STATEFS_TEST_CAT_(a, b)
void STATEFS_TEST_CAT(CTIL_PREFIX, host_test_statefs)(void);
