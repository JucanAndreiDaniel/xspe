;;;; state.lisp - ARC architected state shared by the 16-bit and 32-bit ISAs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Two instruction sets, one state (the same arrangement as AArch32's A32
;;;; and T16). Data memory is little-endian. An instruction is one or two
;;;; little-endian halfwords, and the high halfword of a 32-bit instruction
;;;; is stored first (middle-endian; gas md_number_to_chars_midend). The
;;;; fetch is in exec.lisp. defmem is one declaration for the state, so both
;;;; ISAs share it.
;;;;
;;;; r0-r31 are the general registers (r26 gp, r27 fp, r28 sp, r29 ilink1,
;;;; r30 ilink2, r31 blink). r60 is LP_COUNT. r61 is reserved. r62 is the
;;;; LIMM marker and a write to it is ignored. A read of r63 is the PCL,
;;;; (pc & ~3), and a write to it is ignored. The file has 64 slots so those
;;;; numbers are indices. LP_START and LP_END are their own places, also
;;;; visible to LR/SR. STATUS32 is the flags register. Z N C V are bits
;;;; 11 10 9 8 on every model here. DE L IE are the delay, loop-disable and
;;;; interrupt-enable bits the step and the control instructions use.
;;;;
;;;; Aux registers are a fixed array of 4096 words. An address at or above
;;;; 4096 is the exception :aux. STATUS32, LP_START, LP_END, PC, IDENTITY
;;;; and the exception registers are views of the places below, not a second
;;;; copy in the array. SR to PC and to IDENTITY is ignored.

(in-package :isa.arc)

(defisa arc32 :width 32 :endian :little :state arc
  :doc "32-bit ARC instruction. The high halfword is the first in memory")
(defisa arc16 :width 16 :endian :little :state arc
  :doc "16-bit ARC instruction, one little-endian halfword")

(defstruct (arc (:conc-name arc-))
  (gpr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (status 0 :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (aux (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4096)))
  (limm0 0 :type (unsigned-byte 32))
  (limm1 0 :type (unsigned-byte 32))
  (dly 0 :type (unsigned-byte 8))
  (dtarget 0 :type (unsigned-byte 32))
  (dtaken 0 :type (unsigned-byte 8))
  (dcall 0 :type (unsigned-byte 8))
  (indelay 0 :type (unsigned-byte 8))
  (lp-start 0 :type (unsigned-byte 32))
  (lp-end 0 :type (unsigned-byte 32))
  (res-addr 0 :type (unsigned-byte 32))
  (res-ok 0 :type (unsigned-byte 8))
  ;; Privileged exception, branch-target, interrupt & timer AUX registers
  (eret 0 :type (unsigned-byte 32))
  (erbta 0 :type (unsigned-byte 32))
  (erstatus 0 :type (unsigned-byte 32))
  (ecr 0 :type (unsigned-byte 32))
  (efa 0 :type (unsigned-byte 32))
  (bta 0 :type (unsigned-byte 32))
  (status32-p0 0 :type (unsigned-byte 32))
  (aux-irq-ctrl 0 :type (unsigned-byte 32))
  (int-vec-base 0 :type (unsigned-byte 32))
  (aux-irq-act 0 :type (unsigned-byte 32))
  (icause 0 :type (unsigned-byte 32))
  (irq-select 0 :type (unsigned-byte 32))
  (count0 0 :type (unsigned-byte 32))
  (control0 0 :type (unsigned-byte 32))
  (limit0 #x00FFFFFF :type (unsigned-byte 32))
  (irq-pending 0 :type (unsigned-byte 64))
  (irq-enable 0 :type (unsigned-byte 64))
  (irq-prio (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (trap-param 0 :type (unsigned-byte 8))
  (sleeping 0 :type (unsigned-byte 8))
  (sys-mode 0 :type (unsigned-byte 8))
  ;; MMUv3/v4 JTLB state (256 entries: 64 sets x 4 ways)
  (pid 0 :type (unsigned-byte 32))
  (tlbpd0 0 :type (unsigned-byte 32))
  (tlbpd1 0 :type (unsigned-byte 32))
  (tlbindex 0 :type (unsigned-byte 32))
  (tlbcommand 0 :type (unsigned-byte 32))
  (tlb-pd0 (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (256)))
  (tlb-pd1 (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (256)))
  (tlb-rr 0 :type (unsigned-byte 8))
  (mmu-page-shift 13 :type (unsigned-byte 8))) ; 8 KiB default ARCv2 MMUv3/v4 page

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-div0+ 2)
(defconstant +exc-break+ 3)
(defconstant +exc-swi+ 4)
(defconstant +exc-trap+ 5)
(defconstant +exc-sleep+ 6)
(defconstant +exc-align+ 7)
(defconstant +exc-aux+ 8)
(defconstant +exc-prot+ 9)
(defconstant +exc-itlb+ 10)
(defconstant +exc-dtlb+ 11)
(defconstant +exc-mem+ 12)
(defconstant +exc-priv+ 13)

;;; MMUv3/v4 TLBCOMMAND codes ([ARCISA])
(defconstant +tlb-cmd-write+ 1)
(defconstant +tlb-cmd-read+ 2)
(defconstant +tlb-cmd-getindex+ 3)
(defconstant +tlb-cmd-probe+ 4)
(defconstant +tlb-cmd-writeni+ 5)
(defconstant +tlb-cmd-ivutlb+ 6)

(defexceptions arc :place (arc-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:div0 +exc-div0+) (:break +exc-break+)
          (:swi +exc-swi+) (:trap +exc-trap+) (:sleep +exc-sleep+)
          (:align +exc-align+) (:aux +exc-aux+)
          (:protection +exc-prot+) (:itlb-miss +exc-itlb+)
          (:dtlb-miss +exc-dtlb+) (:mem-error +exc-mem+)
          (:privileged +exc-priv+)))

(defregs arc
  (gpr :count 64 :width 32 :role :gpr :slot arc-gpr)
  (status32 :width 32 :role :flags :codes (v c n z) :slot arc-status
            :fields ((h 0) (e 1 4) (ae 5) (de 6) (u 7) (v 8) (c 9) (n 10) (z 11)
                     (l 12) (dz 13) (sc 14) (es 15) (ad 19) (us 20) (ie 31))))

;; Delay is handled by the step (exec.lisp), so :delay stays 0. A branch
;; body that used core's delay would add insn-bytes, and that is :variable.
(defcontrol arc :pc (arc-pc cpu) :npc (arc-npc cpu)
  :addr-width 32 :insn-bytes :variable :delay 0)

(defmem arc :order :le :addr-width 32)
