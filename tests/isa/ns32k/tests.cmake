# SPDX-License-Identifier: GPL-3.0-or-later
# The National Semiconductor NS32000 family (src/isa/ns32k): decoding and encoders across both
# models (ns32032, ns32532), concrete execution semantics, a program evaluated and lowered to C,
# and gen/opcodes.lisp against a fresh run of tools/isagen/ns32k.lisp.
set(ns32k_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(ns32k_enc ${XSPE_CORE} ${XSPE_NS32K} ${ns32k_t}/run.lisp ${ns32k_t}/enc.lisp)
xspe_eval_test(ns32k_sem ${XSPE_CORE} ${XSPE_NS32K} ${ns32k_t}/run.lisp ${ns32k_t}/sem.lisp)
xspe_eval_test(ns32k_sys ${XSPE_CORE} ${XSPE_NS32K} ${ns32k_t}/sys.lisp)
xspe_eval_test(ns32k_prog ${XSPE_CORE} ${XSPE_NS32K} ${ns32k_t}/prog.lisp ${ns32k_t}/main.lisp)
xspe_lower_test(ns32k ${XSPE_CORE} ${XSPE_NS32K} ${ns32k_t}/prog.lisp)

# gen/opcodes.lisp against a fresh run of its generator: ns32k_regen (tools/isagen/sources.cmake)
