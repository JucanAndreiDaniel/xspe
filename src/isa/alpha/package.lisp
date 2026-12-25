;;;; package.lisp - the ISA.ALPHA package: the DEC Alpha AXP family on one description; its state contract.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.alpha
  (:use :cl :core)
  (:export
    ;; CPU models (model.lisp, model/*.lisp)
    #:alpha-models #:alpha-model-isa #:with-alpha-model
    #:ev4 #:ev45 #:ev5 #:ev56 #:pca56 #:ev6 #:ev67 #:ev68
    ;; the state (state.lisp): one struct for every model
    #:alpha #:make-alpha #:alpha-p #:copy-alpha
    #:alpha-r #:alpha-f #:alpha-pc #:alpha-npc #:alpha-fpcr #:alpha-lock #:alpha-lock-addr
    #:alpha-pcc #:alpha-intr #:alpha-ipr #:alpha-exc #:alpha-faddr #:alpha-exc-sum #:alpha-exc-mask
    #:alpha-shadow #:alpha-palfn #:alpha-stop #:alpha-refused
    #:alpha-ps #:alpha-ipl #:alpha-vptb #:alpha-asn #:alpha-palbr #:alpha-exc-addr
    #:alpha-mm-stat #:alpha-va #:alpha-ptbr #:alpha-ksp #:alpha-esp #:alpha-ssp #:alpha-usp
    #:alpha-unique #:alpha-whami #:alpha-sysvalue #:alpha-mces #:alpha-sirr #:alpha-astrr #:alpha-aster
    #:alpha-fen #:alpha-irq-pending #:alpha-irq-level #:alpha-mmu-en #:alpha-va-48
    #:alpha-itb-tag-reg #:alpha-dtb-tag-reg #:alpha-dtb-alt-cm
    #:alpha-itb-tag #:alpha-itb-pte #:alpha-itb-asn
    #:alpha-dtb-tag #:alpha-dtb-pte #:alpha-dtb-asn
    ;; exception codes (state.lisp)
    #:+exc-opcdec+ #:+exc-unalign-load+ #:+exc-unalign-store+ #:+exc-arith+ #:+exc-call-pal+
    #:+exc-itb-miss+ #:+exc-dtb-miss-single+ #:+exc-dtb-miss-double+
    #:+exc-acv+ #:+exc-for+ #:+exc-fow+ #:+exc-foe+ #:+exc-fen+ #:+exc-interrupt+ #:+exc-mchk+
    ;; IPR constants, MMU/TLB, and PALcode system hooks (state.lisp, mmu.lisp, sys.lisp, pal.lisp)
    #:+alpha-ipr-count+ #:+alpha-tlb-entries+
    #:+ev4-ipr-exc-addr+ #:+ev5-ipr-exc-addr+ #:+ev6-ipr-exc-addr+
    #:+ipr-ps+ #:+ipr-ipl+ #:+ipr-vptb+ #:+ipr-asn+ #:+ipr-palbr+ #:+ipr-exc-addr+
    #:+ipr-exc-sum+ #:+ipr-exc-mask+ #:+ipr-mm-stat+ #:+ipr-va+ #:+ipr-va-form+ #:+ipr-ptbr+
    #:+ipr-ksp+ #:+ipr-esp+ #:+ipr-ssp+ #:+ipr-usp+
    #:+ipr-unique+ #:+ipr-whami+ #:+ipr-sysvalue+ #:+ipr-mces+
    #:+ipr-sirr+ #:+ipr-astrr+ #:+ipr-aster+ #:+ipr-fen+
    #:alpha-ipr-read #:alpha-ipr-write #:alpha-ipr-read-gen #:alpha-ipr-write-gen
    #:alpha-arch-ipr-read #:alpha-arch-ipr-write #:alpha-set-ps #:alpha-va-form
    #:alpha-itb-insert #:alpha-itb-ia #:alpha-itb-iap #:alpha-itb-is
    #:alpha-dtb-insert #:alpha-dtb-ia #:alpha-dtb-iap #:alpha-dtb-is
    #:alpha-pt-walk #:alpha-mmu-translate
    #:alpha-sys-load #:alpha-sys-store #:alpha-sys-fetch
    #:alpha-pal-vector #:alpha-deliver-exception #:alpha-check-interrupts #:alpha-reset-sys
    ;; the encodings (defalpha.lisp, gen/opcodes.lisp)
    #:defalphaenc #:defalpha #:alpha-encoding #:alpha-encodings
    ;; the guest role (exec.lisp, pal.lisp, asm.lisp), per model: ev5-step, ev6-run ...
    #:alpha-pal-hook #:alpha-assemble
    ;; the canonical quiet NaN, for software completion (ieee.lisp)
    #:+canonical-nan-t+ #:+canonical-nan-s+
    ;; the host role (enc.lisp, cost.lisp)
    #:alpha-encoder-name #:alpha-emit32 #:alpha-insn-cycles #:alpha-insn-cost-units))
