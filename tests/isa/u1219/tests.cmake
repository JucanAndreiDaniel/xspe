# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC 1219 (src/isa/u1219): the manuals' worked examples, the one's complement corners, the teletype,
# the interrupts, the channels, the refusals, the time and the encoders (u1219_sem); our program, assembled,
# run by the interpreter to its STOP and lowered to C (u1219_prog, lower_u1219); two computers on an
# intercomputer link (u1219_ic, lower_u1219_ic). The same words of the program give the same memory and the
# same time on [U1219-SE]'s emulator (src/isa/u1219/README.md, "Checked against the oracle").
set(u1219_t ${CMAKE_CURRENT_LIST_DIR})
xspe_u1219_files(XSPE_U1219_ALL "u1219")
xspe_eval_test(u1219_sem ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/run.lisp ${u1219_t}/sem.lisp)
xspe_eval_test(u1219_sys ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/sys.lisp)
xspe_eval_test(u1219_prog ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/prog.lisp ${u1219_t}/main.lisp)
xspe_lower_test(u1219 ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/prog.lisp)
# two computers on an intercomputer link (ic.lisp): evaluated and lowered
xspe_eval_test(u1219_ic ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/ic.lisp ${u1219_t}/main.lisp)
xspe_lower_test(u1219_ic ${XSPE_CORE} ${XSPE_U1219_ALL} ${u1219_t}/ic.lisp)
