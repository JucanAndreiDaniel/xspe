/* statethr.h - tests/lower/statethr.lisp's test-only host functions, declared before the generated C (it is
 * force-included in every file compiled, so it includes nothing) */
#define STATETHR_TEST_CAT_(a, b) a##_##b
#define STATETHR_TEST_CAT(a, b) STATETHR_TEST_CAT_(a, b)
void STATETHR_TEST_CAT(CTIL_PREFIX, host_test_save)(void);
void STATETHR_TEST_CAT(CTIL_PREFIX, host_test_load)(void);
