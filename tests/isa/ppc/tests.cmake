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
