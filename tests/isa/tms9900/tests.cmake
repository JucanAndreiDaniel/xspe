# SPDX-License-Identifier: GPL-3.0-or-later
# The Texas Instruments TMS9900 16-bit CPU (src/isa/tms9900): evaluated and C99-lowered tests.
set(tms9900_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(tms9900_sem ${XSPE_CORE} ${XSPE_TMS9900} ${tms9900_t}/sem.lisp)
xspe_eval_test(tms9900_sys ${XSPE_CORE} ${XSPE_TMS9900} ${tms9900_t}/sys.lisp)
xspe_lower_test(tms9900 ${XSPE_CORE} ${XSPE_TMS9900} ${tms9900_t}/low.lisp)
