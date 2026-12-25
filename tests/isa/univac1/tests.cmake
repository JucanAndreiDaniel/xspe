# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC I (src/isa/univac1): the manuals' worked examples (univac1_sem); our program, run by the
# interpreter under ctil --eval and lowered to C (univac1_prog, lower_univac1).
set(univac1_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(univac1_sem ${XSPE_CORE} ${XSPE_UNIVAC1} ${univac1_t}/sem.lisp)
xspe_eval_test(univac1_sys ${XSPE_CORE} ${XSPE_UNIVAC1} ${univac1_t}/sys.lisp)
xspe_eval_test(univac1_prog ${XSPE_CORE} ${XSPE_UNIVAC1} ${univac1_t}/prog.lisp ${univac1_t}/run.lisp)
xspe_lower_test(univac1 ${XSPE_CORE} ${XSPE_UNIVAC1} ${univac1_t}/prog.lisp)
