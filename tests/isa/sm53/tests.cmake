# SPDX-License-Identifier: GPL-3.0-or-later
# SM53 (docs/a64-from-sail.md): the hand-written semantics on sample values.
set(sm53_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(sm53_sem ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/sem.lisp)
