# SPDX-License-Identifier: GPL-3.0-or-later
# SM53 (docs/a64-from-sail.md): the hand-written semantics on sample values.
set(sm53_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(sm53_sem ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/sem.lisp)
xspe_eval_test(sm53_prog ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/prog.lisp ${sm53_t}/run.lisp)
xspe_lower_test(sm53 ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/prog.lisp)
xspe_eval_test(sm53_fp ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/fp.lisp ${sm53_t}/fprun.lisp)
xspe_lower_run(lower_sm53fp sm53fp ${XSPE_CORE} ${XSPE_SM53} ${sm53_t}/fp.lisp)
