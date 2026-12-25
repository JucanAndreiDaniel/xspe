# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 180 Virtual State ISA (src/isa/cy180): encode/decode round-trips,
# concrete 64-bit integer/PVA/memory/float/branch/exchange semantics, and
# assembled program evaluated and lowered to C.
set(cy180_t ${CMAKE_CURRENT_LIST_DIR})
xspe_cy180_files(cy180_flat_files cy180 OFF)
xspe_eval_test(cy180_enc ${XSPE_CORE} ${cy180_flat_files} ${cy180_t}/enc.lisp)
xspe_eval_test(cy180_sem ${XSPE_CORE} ${cy180_flat_files} ${cy180_t}/sem.lisp)
xspe_eval_test(cy180_sys ${XSPE_CORE} ${cy180_flat_files} ${cy180_t}/sys.lisp)
xspe_eval_test(cy180_prog ${XSPE_CORE} ${cy180_flat_files} ${cy180_t}/prog.lisp ${cy180_t}/run.lisp)
xspe_lower_test(cy180 ${XSPE_CORE} ${cy180_flat_files} ${cy180_t}/prog.lisp)
