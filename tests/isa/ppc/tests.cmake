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
xspe_ppc_files(PPU_LE ppc64le OFF)
xspe_eval_test(ppu_bytes_le ${XSPE_CORE} ${PPU_LE} ${PPU_T}/harness.lisp ${PPU_T}/bytes.lisp)
# the 32-bit model (gekko, the GameCube's 750): int.lisp's programs where 32-bit registers give
# other values, and the 64-bit instructions, VMX and fsqrt absent
xspe_ppc_files(PPU_G32 gekko OFF)
xspe_eval_test(ppu_g32 ${XSPE_CORE} ${PPU_G32} ${PPU_T}/harness.lisp ${PPU_T}/g32.lisp)
# its operating environment (src/isa/ppc/oea.lisp): MSR, the SPR moves, exceptions to their vectors
# and rfi back, BAT translation, the time base and the decrementer
xspe_eval_test(ppu_oea ${XSPE_CORE} ${PPU_G32} ${PPU_T}/harness.lisp ${PPU_T}/oea.lisp)
# its paired singles (src/isa/ppc/ps.lisp, gen/ps.lisp): the encodings against Dolphin's decode
# tables, the operations, the quantized loads and stores, the single forms, the estimates
xspe_eval_test(ppu_ps ${XSPE_CORE} ${PPU_G32} ${PPU_T}/harness.lisp ${PPU_T}/ps.lisp)
# the quantized loads and stores evaluated and lowered to C: both must print the same
xspe_eval_test(ppu_pslower ${XSPE_CORE} ${PPU_G32} ${PPU_T}/pslower.lisp ${PPU_T}/run.lisp)
xspe_lower_test(ppu_pslower ${XSPE_CORE} ${PPU_G32} ${PPU_T}/pslower.lisp)
# and under a machine's memory map whose reads give more bits than the access (widebus.lisp)
xspe_ppc_files(PPU_G32_BUS gekko ON)
xspe_lower_test(ppu_pslower_bus ${XSPE_CORE} ${PPU_G32_BUS} ${PPU_T}/widebus.lisp ${PPU_T}/pslower.lisp)
# the same programs through a machine's memory map (the ppc-bus switch, src/isa/ppc/bus.lisp, whose
# own definitions are the flat memory): the same output
ctil_golden(ppu_g32_bus --eval ${XSPE_GOLDEN_DIR}/ppu_g32.out
    ${XSPE_CORE} ${PPU_G32_BUS} ${PPU_T}/harness.lisp ${PPU_T}/g32.lisp)
ctil_golden(ppu_oea_bus --eval ${XSPE_GOLDEN_DIR}/ppu_oea.out
    ${XSPE_CORE} ${PPU_G32_BUS} ${PPU_T}/harness.lisp ${PPU_T}/oea.lisp)
ctil_golden(ppu_ps_bus --eval ${XSPE_GOLDEN_DIR}/ppu_ps.out
    ${XSPE_CORE} ${PPU_G32_BUS} ${PPU_T}/harness.lisp ${PPU_T}/ps.lisp)
# a machine's own definitions of the accesses, in its own package, are the ones the CPU calls
xspe_eval_test(ppu_busmachine ${XSPE_CORE} ${PPU_G32_BUS} ${PPU_T}/busmachine.lisp)
# gen/ps.lisp against a fresh run of its generator: ppc_regen (tools/isagen/sources.cmake)
# the results Book I leaves undefined: the Cell's where a PS3 shows them, else undefined
xspe_eval_test(ppu_undef ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/harness.lisp ${PPU_T}/undef.lisp)
xspe_eval_test(ppu_undef_le ${XSPE_CORE} ${PPU_LE} ${PPU_T}/harness.lisp ${PPU_T}/undef.lisp)
# broadway (Wii PowerPC 750CL) and espresso (Wii U tri-core 750CL-derived): OEA, high BATs,
# paired singles, PVR/HID4/HID5/PIR/UPIR, evaluated and lowered to C
xspe_ppc_files(PPU_BROADWAY broadway OFF)
xspe_eval_test(ppu_broadway ${XSPE_CORE} ${PPU_BROADWAY} ${PPU_T}/harness.lisp ${PPU_T}/broadway.lisp)
xspe_eval_test(ppu_broadway_lower ${XSPE_CORE} ${PPU_BROADWAY} ${PPU_T}/broadwaylower.lisp ${PPU_T}/run.lisp)
xspe_lower_test(ppu_broadway ${XSPE_CORE} ${PPU_BROADWAY} ${PPU_T}/broadwaylower.lisp)
# same-ISA / different-model: 32-bit Broadway guest on PPU alongside 64-bit Cell host on PPU-CELL
xspe_ppc_files(PPU_BROADWAY_CELL broadway ON cell)
xspe_eval_test(ppu_host_model ${XSPE_CORE} ${PPU_BROADWAY_CELL} ${XSPE_ISEL_CORE} ${XSPE_ISEL_PPC} ${PPU_T}/hostmodel.lisp)
xspe_ppc_files(PPU_ESPRESSO espresso OFF)
xspe_eval_test(ppu_espresso ${XSPE_CORE} ${PPU_ESPRESSO} ${PPU_T}/harness.lisp ${PPU_T}/espresso.lisp)
xspe_eval_test(ppu_espresso_lower ${XSPE_CORE} ${PPU_ESPRESSO} ${PPU_T}/espressolower.lisp ${PPU_T}/run.lisp)
xspe_lower_test(ppu_espresso ${XSPE_CORE} ${PPU_ESPRESSO} ${PPU_T}/espressolower.lisp)
# declarative Cell PPU (PPE) cost model: instruction classes, cache tiers, GDDR3 readback penalty
xspe_eval_test(ppu_cost ${XSPE_CORE} ${XSPE_PPC} ${PPU_T}/cost.lisp)

# the Cell's 64-bit operating environment (cellhv: oea64.lisp, slb.lisp): MSR, SPRs, the interrupts,
# the SLB, and the translation called directly; then the same accesses through a bus (oea64bus.lisp).
# The golden files are accepted by hand (XSPE_ACCEPT) after each line is checked against Book III.
xspe_ppc_files(PPU_64HV cellhv OFF)
xspe_eval_test(ppu_oea64 ${XSPE_CORE} ${PPU_64HV} ${PPU_T}/harness.lisp ${PPU_T}/oea64.lisp)
xspe_ppc_files(PPU_64HV_BUS cellhv ON)
xspe_eval_test(ppu_oea64_bus ${XSPE_CORE} ${PPU_64HV_BUS} ${PPU_T}/harness.lisp ${PPU_T}/oea64bus.lisp)
