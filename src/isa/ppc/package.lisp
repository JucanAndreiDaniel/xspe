;;;; package.lisp - the ISA.PPC package: the PPU (PowerPC 64 + VMX); exports the state contract other areas use.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.ppc
  (:use :cl :core)
  (:export
    #:ppu #:make-ppu #:ppu-p #:copy-ppu #:ppu-gpr #:ppu-fpr #:ppu-vr #:ppu-cr #:ppu-lr #:ppu-ctr
    #:ppu-xer #:ppu-fpscr #:ppu-vscr #:ppu-pc #:ppu-npc #:ppu-reserve-addr #:ppu-reserve-valid
    #:ppu-reserve-data #:ppu-reserve-data-lo #:ppu-vrsave #:ppu-exc #:ppu-fpx #:lv2-syscall #:hle-trap #:ppu-execute #:ppu-decode
    #:ppu-step #:ppu-run #:ppu-assemble #:ppu-load-program
    #:host-timebase #:ppu-timebase #:+ppu-timebase-hz+
    ;; a model with :oea (oea.lisp): its state, exceptions, translation, the machine's hooks
    #:ppu-msr #:ppu-hid2 #:ppu-spr #:ppu-sr #:ppu-tbo #:ppu-dec-tb #:ppc-take-exception #:ppc-interrupt
    #:ppc-deliver #:ppc-translate #:+ppc-no-bat+ #:ppu-dec-written #:ppu-locked-dma
    #:+spr-ibat4u+ #:+spr-dbat4u+ #:+spr-hid4+ #:+spr-hid5+ #:+spr-pir+ #:+spr-upir+
    ;; a model with :oea64 (oea64.lisp, slb.lisp): its state, the exceptions, the translation, the hooks
    #:ppu-hdec-tb #:ppu-dec-due #:ppu-hdec-due #:ppu-slb-e #:ppu-slb-v #:ppu-tlb-ea #:ppu-tlb-pa
    #:ppu-link-ctx #:ppu-mmu-gen #:ppu-kern-gen
    #:ppu-fault-srr1 #:ppc64-translate #:+ppc64-fault+
    #:ppc64-pte-search #:ppc64-pp-read-p #:ppc64-pp-write-p
    #:+acc-load+ #:+acc-store+ #:+acc-fetch+ #:ppc64-phys-read64 #:ppc64-phys-write64
    #:ppc64-dec-pending #:ppc64-hdec-pending #:ppu-ctrl-written #:ppu-shared-spr-written #:ppu-other-spr
    #:ppu-tlb-invalidated
    ;; a model with :paired-singles (ps.lisp)
    #:ppu-ps1
    ;; a machine's memory map under the accesses (bus.lisp, the ppc-bus switch): the machine defines them again
    #:ppc-bus-read8 #:ppc-bus-read16 #:ppc-bus-read32 #:ppc-bus-read64 #:ppc-bus-write8 #:ppc-bus-write16
    #:ppc-bus-write32 #:ppc-bus-write64 #:ppc-bus-fetch32 #:ppc-bus-read128 #:ppc-bus-write128
    #:ppc-bus-cas32 #:ppc-bus-cas64
    ;; and what its two threads owe each other (slb.lisp)
    #:ppc64-phys-cas64 #:ppc-fence #:ppc-icbi
    #:ppu-host-isa
    ;; declarative Cell PPU cost model (cost.lisp)
    #:*ppc-cost* #:cell-ppu #:ppc-insn-class #:ppc-insn-cost #:ppc-insn-cost-units
    #:ppc-working-set-latency-cycles #:ppc-gddr3-transfer-ns #:ppc-work-cost-ns))

(in-package :isa.ppc)

;;; Same-ISA / different-model builds (e.g. a 32-bit Broadway/Gekko guest on a 64-bit Cell PPU host):
;;; the guest model holds PPU, and a second host model loaded after it (cell) gets PPU-CELL on the same
;;; state without filtering instructions out of either model. Single-model builds keep PPU alone.
(define-model-family ppc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ppu-models () (family-models 'ppc))

  (defun ppu-isa (model)
    "the PPU ISA of MODEL (nil: the build's first model)"
    (if model (model-isa-of model 'ppu) 'ppu))

  (defun ppu-host-isa ()
    "the host PPU ISA for tile derivation and code emission: cell's own ISA when a
     guest model of another PowerPC variant holds PPU, else PPU"
    (if (find-model 'cell nil) (model-isa-of 'cell 'ppu) 'ppu)))
