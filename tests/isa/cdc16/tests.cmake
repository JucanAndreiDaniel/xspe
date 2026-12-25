# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 16-bit line (src/isa/cdc16): semantics on hand-worked cases from the
# 1700 and Cyber 18 manuals, the encodings, and a program evaluated and lowered to C.
set(cdc16_t ${CMAKE_CURRENT_LIST_DIR})
xspe_cdc16_files(cdc16_l "cdc1700;cy18" ON)
xspe_eval_test(cdc16_sem ${XSPE_CORE} ${cdc16_l} ${cdc16_t}/run.lisp ${cdc16_t}/sem.lisp)
xspe_eval_test(cdc16_sys ${XSPE_CORE} ${cdc16_l} ${cdc16_t}/sys.lisp)
xspe_eval_test(cdc16_enc ${XSPE_CORE} ${cdc16_l} ${cdc16_t}/enc.lisp)
xspe_eval_test(cdc16_prog ${XSPE_CORE} ${cdc16_l} ${cdc16_t}/prog.lisp ${cdc16_t}/main.lisp)
xspe_lower_test(cdc16 ${XSPE_CORE} ${cdc16_l} ${cdc16_t}/prog.lisp)
