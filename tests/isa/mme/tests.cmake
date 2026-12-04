# SPDX-License-Identifier: GPL-3.0-or-later
# The Maxwell 3D engine's macro unit (src/isa/mme): its instructions on edge
# values worked out by hand (ctil --eval), and a macro that never ends, cut off
# (lowered to C: too many steps for --eval). maxwell_engines
# (tests/isa/maxwell) runs whole macros against ScarletNX's interpreter.
set(mme_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(mme_sem ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${mme_t}/sem.lisp)
xspe_lower_test(mme ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${mme_t}/prog.lisp)
