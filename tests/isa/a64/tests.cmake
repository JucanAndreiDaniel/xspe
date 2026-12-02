# SPDX-License-Identifier: GPL-3.0-or-later
# A64 (docs/a64-from-sail.md): the integer data-processing group on words
# llvm-mc encoded, and a program evaluated and lowered to C.
set(a64_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(a64_sem ${XSPE_CORE} ${XSPE_A64} ${a64_t}/sem.lisp)
xspe_eval_test(a64_prog ${XSPE_CORE} ${XSPE_A64} ${a64_t}/prog.lisp ${a64_t}/run.lisp)
xspe_lower_test(a64 ${XSPE_CORE} ${XSPE_A64} ${a64_t}/prog.lisp)
