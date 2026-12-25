# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC 1100 (src/isa/u1100): the manuals' worked examples on the 1108 and the 1107 (u1100_sem); our
# program, assembled and written by the run-time encoders, run by the interpreter and lowered to C
# (u1100_prog, lower_u1100).
set(u1100_t ${CMAKE_CURRENT_LIST_DIR})
xspe_u1100_files(XSPE_U1100_ALL "u1108;u1107")
xspe_eval_test(u1100_sem ${XSPE_CORE} ${XSPE_U1100_ALL} ${u1100_t}/sem.lisp)
xspe_eval_test(u1100_sys ${XSPE_CORE} ${XSPE_U1100_ALL} ${u1100_t}/sys.lisp)
xspe_eval_test(u1100_prog ${XSPE_CORE} ${XSPE_U1100_ALL} ${u1100_t}/prog.lisp ${u1100_t}/run.lisp)
xspe_lower_test(u1100 ${XSPE_CORE} ${XSPE_U1100_ALL} ${u1100_t}/prog.lisp)
