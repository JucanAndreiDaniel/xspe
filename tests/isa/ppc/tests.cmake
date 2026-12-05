# SPDX-License-Identifier: GPL-3.0-or-later
# PPU: assembled programs run through ppu-step (ctil --eval, golden output).
set(PPU_T ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(ppu_int ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/int.lisp)
xspe_eval_test(ppu_flow ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/flow.lisp)
# stwcx. and stdcx. as host compare-and-swaps (the ppc-cas switch,
# XSPE_THREADS_HOST): with one thread, the same results
ctil_golden(ppu_flow_cas --eval ${XSPE_GOLDEN_DIR}/ppu_flow.out
    ${XSPE_CORE} ${xspe_tests}/core/casmode.lisp ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/flow.lisp)
xspe_eval_test(ppu_fpu ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/fpu.lisp)
# The same cases in an hle build (the build model first): the values of ppu_fpu, the FPSCR as
# the moves left it (src/isa/ppc/fpu.lisp's fp-flags)
set(ppu_hle ${PPU_T}/../spu/hlebuild.lisp)
xspe_eval_test(ppu_fpu_hle ${XSPE_CORE} ${ppu_hle} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/fpu.lisp)
# Every float instruction on 40 operand triples of every class, in each rounding mode and from
# three FPSCR states: per instruction, the sums of FRT, of the FPSCR and of the CR. In an hle
# build FRT's sums are the same and the FPSCR's are those of the moves alone
xspe_eval_test(ppu_fpsum ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/fpsum.lisp)
xspe_eval_test(ppu_fpsum_hle ${XSPE_CORE} ${ppu_hle} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/fpsum.lisp)
xspe_eval_test(ppu_vmx ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/vmx.lisp)
# the whole-register shifts evaluated and lowered to C: both must print the same
xspe_eval_test(ppu_vshift ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/vlower.lisp ${PPU_T}/run.lisp)
xspe_lower_test(ppu_vshift ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/vlower.lisp)
xspe_eval_test(ppu_decode ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/decode.lisp)

# the PowerPC model (core's defmodel, src/isa/ppc/model/<name>.lisp): the build's and another
xspe_eval_test(ppu_model ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/model.lisp)

# the byte order is the model's: one program under cell and under ppc64le
xspe_eval_test(ppu_bytes ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/bytes.lisp)
list(TRANSFORM XSPE_PPC REPLACE "/model/${XSPE_PPC_MODEL}\\.lisp$" "/model/ppc64le.lisp" OUTPUT_VARIABLE PPU_LE)
xspe_eval_test(ppu_bytes_le ${XSPE_CORE} ${PPU_LE} ${PPU_T}/harness.lisp ${PPU_T}/bytes.lisp)
# the results Book I leaves undefined: the Cell's where a PS3 shows them, else undefined
xspe_eval_test(ppu_undef ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/undef.lisp)
xspe_eval_test(ppu_undef_le ${XSPE_CORE} ${PPU_LE} ${PPU_T}/harness.lisp ${PPU_T}/undef.lisp)
