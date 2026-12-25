# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 12-bit line (src/isa/cdc12): semantics on the manuals' examples and
# hand-worked values in every model, the encodings (round trips, refusals,
# prices), and a program evaluated and lowered to C.
set(cdc12_t ${CMAKE_CURRENT_LIST_DIR})
# every model and the no-device io.lisp, whatever the build selects
xspe_cdc12_files(cdc12_l "cdc160;cdc160a;pp6000;pp170" ON)
xspe_eval_test(cdc12_sem ${XSPE_CORE} ${cdc12_l} ${cdc12_t}/run.lisp ${cdc12_t}/sem.lisp)
xspe_eval_test(cdc12_sys ${XSPE_CORE} ${cdc12_l} ${cdc12_t}/sys.lisp)
xspe_eval_test(cdc12_enc ${XSPE_CORE} ${cdc12_l} ${cdc12_t}/enc.lisp)
xspe_eval_test(cdc12_prog ${XSPE_CORE} ${cdc12_l} ${cdc12_t}/prog.lisp ${cdc12_t}/main.lisp)
xspe_lower_test(cdc12 ${XSPE_CORE} ${cdc12_l} ${cdc12_t}/prog.lisp)
