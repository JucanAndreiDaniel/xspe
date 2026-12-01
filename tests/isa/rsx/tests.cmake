# SPDX-License-Identifier: GPL-3.0-or-later
# The RSX: command buffers through the FIFO, the methods' effects on the
# abstract graphics state, and their Vulkan plans (ctil --eval, golden output).
set(rsx_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(rsx_fifo ${XSPE_CORE} ${XSPE_RSX} ${rsx_t}/util.lisp ${rsx_t}/fifo.lisp)
# RSX -> Vulkan: the method table, format tables against the registry, plans
xspe_eval_test(rsx_plan ${XSPE_CORE} ${XSPE_RSX} ${XSPE_VK_PINNED} ${rsx_t}/util.lisp ${rsx_t}/plan.lisp)
# the vertex and fragment programs: decoders, listings of GTA SA's programs, the interpreters
xspe_eval_test(rsx_vp ${XSPE_CORE} ${XSPE_RSX} ${rsx_t}/gta.lisp ${rsx_t}/vp.lisp)
xspe_eval_test(rsx_fp ${XSPE_CORE} ${XSPE_RSX} ${rsx_t}/gta.lisp ${rsx_t}/fp.lisp)
