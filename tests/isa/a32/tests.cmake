# SPDX-License-Identifier: GPL-3.0-or-later
# AArch32 (docs/a32-from-sail.md): A32, T32 and T16 on words llvm-mc encoded, and a
# program evaluated and lowered to C.
set(a32_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(a32_sem ${XSPE_CORE} ${XSPE_A32} ${a32_t}/sem.lisp)
xspe_eval_test(a32_prog ${XSPE_CORE} ${XSPE_A32} ${a32_t}/prog.lisp ${a32_t}/run.lisp)
xspe_lower_test(a32 ${XSPE_CORE} ${XSPE_A32} ${a32_t}/prog.lisp)
