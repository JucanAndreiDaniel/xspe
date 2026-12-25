# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 60-bit CP (src/isa/cdc60): semantics on the manual's examples and
# hand-worked values in every model, the encodings, the floating point on
# many operands (its golden checked against DtCyber's float.c: README.md,
# "Cross-check"), and a program evaluated and lowered to C.
set(cdc60_t ${CMAKE_CURRENT_LIST_DIR})
xspe_cdc60_files(cdc60_l "cdc6600;cdc7600;cyber173;cyber175;cyber865" ON)
xspe_eval_test(cdc60_sem ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/run.lisp ${cdc60_t}/sem.lisp)
xspe_eval_test(cdc60_sys ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/sys.lisp)
xspe_eval_test(cdc60_enc ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/enc.lisp)
xspe_eval_test(cdc60_fcheck ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/fcheck.lisp)
xspe_eval_test(cdc60_fcheck175 ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/fcheck.lisp ${cdc60_t}/fcheck175.lisp)
xspe_eval_test(cdc60_prog ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/prog.lisp ${cdc60_t}/main.lisp)
xspe_lower_test(cdc60 ${XSPE_CORE} ${cdc60_l} ${cdc60_t}/prog.lisp)
