# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 200 / Model 205 ISA (src/isa/cy200): encode/decode round-trips,
# scalar 32/64-bit ALU/float/bit-addressed memory semantics, memory-to-memory
# vector & control-vector bit-masking/gather/scatter/compress/reduction, and
# assembled scalar+vector program evaluated and lowered to C.
set(cy200_t ${CMAKE_CURRENT_LIST_DIR})
xspe_cy200_files(cy200_flat_files cy205 OFF)
xspe_eval_test(cy200_enc ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/enc.lisp)
xspe_eval_test(cy200_sem ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/sem.lisp)
xspe_eval_test(cy200_sys ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/sys.lisp)
xspe_eval_test(cy200_vec ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/vec.lisp)
xspe_eval_test(cy200_prog ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/prog.lisp ${cy200_t}/run.lisp)
xspe_lower_test(cy200 ${XSPE_CORE} ${cy200_flat_files} ${cy200_t}/prog.lisp)
