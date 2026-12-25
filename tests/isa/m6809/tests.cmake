# SPDX-License-Identifier: GPL-3.0-or-later
# The Motorola MC6809 CPU (src/isa/m6809): evaluated and C99-lowered tests.
set(m6809_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(m6809_sem ${XSPE_CORE} ${XSPE_M6809} ${m6809_t}/sem.lisp)
xspe_eval_test(m6809_sys ${XSPE_CORE} ${XSPE_M6809} ${m6809_t}/sys.lisp)
xspe_lower_test(m6809 ${XSPE_CORE} ${XSPE_M6809} ${m6809_t}/low.lisp)
