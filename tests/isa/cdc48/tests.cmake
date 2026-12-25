# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 48-bit line (src/isa/cdc48): semantics on hand-worked cases from the
# 1604 manual, the encodings, and a program evaluated and lowered to C.
set(cdc48_t ${CMAKE_CURRENT_LIST_DIR})
xspe_cdc48_files(cdc48_l "cdc1604" ON)
xspe_eval_test(cdc48_sem ${XSPE_CORE} ${cdc48_l} ${cdc48_t}/run.lisp ${cdc48_t}/sem.lisp)
xspe_eval_test(cdc48_sys ${XSPE_CORE} ${cdc48_l} ${cdc48_t}/sys.lisp)
xspe_eval_test(cdc48_enc ${XSPE_CORE} ${cdc48_l} ${cdc48_t}/enc.lisp)
xspe_eval_test(cdc48_prog ${XSPE_CORE} ${cdc48_l} ${cdc48_t}/prog.lisp ${cdc48_t}/main.lisp)
xspe_lower_test(cdc48 ${XSPE_CORE} ${cdc48_l} ${cdc48_t}/prog.lisp)
