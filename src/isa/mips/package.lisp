;;;; package.lisp - the ISA.MIPS package: MIPS (the PS1's R3000A, the PS2's R5900) on one abstract machine; its state contract.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.mips
  (:use :cl :core)
  ;; its own RAISE, BRANCH-TO, NULLIFY and LINK-ADDRESS (state.lisp), not
  ;; core's (docs/norm.md): deprecated until converted
  (:shadow #:raise #:branch-to #:nullify #:link-address)
  (:export
    ;; CPU models (model.lisp, model/*.lisp)
    #:defmipsmodel #:mips-models #:mips-model-isa #:mips-model-prop #:mips-model-features
    #:defmipsmacro #:mips-resolve
    #:r3000a #:r5900
    ;; the state (state.lisp): one struct for every model
    #:mips #:make-mips #:mips-p #:copy-mips
    #:mips-gpr #:mips-gprhi #:mips-hi #:mips-lo #:mips-hi1 #:mips-lo1 #:mips-sa
    #:mips-pc #:mips-npc #:mips-nnpc #:mips-bd #:mips-jmp #:mips-exc
    #:mips-ldr #:mips-ldv #:mips-lfr #:mips-lfv #:mips-bt
    #:mips-cop0 #:mips-fpr #:mips-fcr31 #:mips-facc #:mips-cop2d #:mips-cop2c #:mips-vf
    #:+exc-none+ #:+exc-illegal+ #:+exc-syscall+ #:+exc-break+ #:+exc-overflow+
    #:+exc-adel+ #:+exc-ades+ #:+exc-trap+ #:+exc-cpu+ #:+exc-ibe+ #:+exc-dbe+
    ;; a machine's bus (bus.lisp, XSPE_MIPS_BUS): defined again by the machine
    #:mips-bus-read8 #:mips-bus-read16 #:mips-bus-read32 #:mips-bus-read64 #:mips-bus-read128
    #:mips-bus-write8 #:mips-bus-write16 #:mips-bus-write32 #:mips-bus-write64 #:mips-bus-write128
    ;; the R5900's (ee.lisp, cop0.lisp, fpu.lisp, vu0.lisp)
    #:mips-cpcond0 #:mips-cop0x #:mips-tlb #:mips-vacc
    #:r5900-exc-code #:r5900-take-exception #:r5900-take-level2
    #:r5900-interrupt-p #:r5900-take-interrupt #:r5900-reset-cop0
    ;; the encodings (defmips.lisp, gen/opcodes.lisp)
    #:defmipsenc #:defmips #:mips-encoding #:mips-encodings
    ;; the guest role (exec.lisp, asm.lisp), per model: r3000a-step, r5900-run ...
    #:mips-fetch #:mips-assemble #:mips-load-program #:mips-reset
    ;; the R3000A's coprocessor 0 (cop0r3k.lisp): exceptions and interrupts
    #:+exc-interrupt+ #:r3000a-exc-code #:r3000a-take-exception #:r3000a-interrupt
    #:r3000a-interrupt-pending-p #:r3000a-sys-step #:r3000a-sys-run #:r3000a-reset
    ;; the R3000A's coprocessor 2, the GTE (gte.lisp): its registers 0-63
    #:gte-read #:gte-write
    ;; the host role (enc.lisp)
    #:mips-emit32 #:mips-encoder-name))
