/* threads.h - the test-only host function of tests/rec/threads.lisp (threads.c).
 * lowcmp force-includes it into every file of the compile, the resolute's
 * unix.c too, before that file's feature macros: so no system header here, and
 * the prefix pasted from the command line's -DCTIL_PREFIX.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#define REC_THREADS_PASTE(p, n) p##_##n
#define REC_THREADS_N(p, n) REC_THREADS_PASTE(p, n)

void REC_THREADS_N(CTIL_PREFIX, host_test_threads)(__UINT32_TYPE__ n);
