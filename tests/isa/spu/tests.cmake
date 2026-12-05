# SPDX-License-Identifier: GPL-3.0-or-later
# SPU and MFC: short assembled programs (ctil --eval, golden output).
set(spu_t ${CMAKE_CURRENT_LIST_DIR})
set(spu_lisp ${PROJECT_SOURCE_DIR}/src/isa/spu)

xspe_eval_test(spu_isa ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/isa.lisp)
xspe_eval_test(spu_alu ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/alu.lisp)
xspe_eval_test(spu_branch ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/branch.lisp)
xspe_eval_test(spu_float ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/float.lisp)
# the float instructions on the IEEE primitives and the FPSCR flags
xspe_eval_test(spu_fpscr ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/fpscr.lisp)
# an hle build: the single-precision FPSCR flags left out (src/isa/spu/float.lisp, fpscr-or)
xspe_eval_test(spu_fpscr_hle ${XSPE_CORE} ${spu_t}/hlebuild.lisp ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/fpscrhle.lisp)
xspe_eval_test(spu_dma ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/dma.lisp)
# getllar, putllc and putlluc in their line's stripe (the spu-cas switch,
# XSPE_THREADS_HOST): with one thread, the same results
ctil_golden(spu_dma_cas --eval ${XSPE_GOLDEN_DIR}/spu_dma.out
    ${XSPE_CORE} ${xspe_tests}/core/casmode.lisp ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/dma.lisp)
# every write into the LS from the SPU's side through the write hook, with its range
xspe_eval_test(spu_lswrite ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/lswrite.lisp)
# interrupts, the list stall-and-notify and the decrementer
xspe_eval_test(spu_intr ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/intr.lisp)
