# SPDX-License-Identifier: GPL-3.0-or-later
# The Motorola MC6800/MC6801/MC6803 CPU (src/isa/m6800): evaluated and C99-lowered tests.
set(m6800_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(m6800_sem ${XSPE_CORE} ${XSPE_M6800} ${m6800_t}/sem.lisp)
xspe_eval_test(m6800_sys ${XSPE_CORE} ${XSPE_M6800} ${m6800_t}/sys.lisp)
xspe_lower_test(m6800 ${XSPE_CORE} ${XSPE_M6800} ${m6800_t}/low.lisp)
