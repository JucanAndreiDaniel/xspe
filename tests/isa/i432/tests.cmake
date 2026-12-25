# SPDX-License-Identifier: GPL-3.0-or-later
# The iAPX 432 GDP (src/isa/i432): the tables and the operators against [I432-GDP]'s rules (i432_sem); our
# program, assembled and written by the run-time writer, run by the interpreter and lowered to C
# (i432_prog, lower_i432).
set(i432_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(i432_sem ${XSPE_CORE} ${XSPE_I432} ${i432_t}/sem.lisp)
xspe_eval_test(i432_sys ${XSPE_CORE} ${XSPE_I432} ${i432_t}/sys.lisp)
xspe_eval_test(i432_prog ${XSPE_CORE} ${XSPE_I432} ${i432_t}/prog.lisp ${i432_t}/run.lisp)
xspe_lower_test(i432 ${XSPE_CORE} ${XSPE_I432} ${i432_t}/prog.lisp)
