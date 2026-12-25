;;;; exec.lisp - Zilog eZ80 generated DEFINSNs, executors, decoders, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ez80)

(define-ez80-table ez80   "M"  ez80-main-entries)
(define-ez80-table ez80cb "CB" ez80-cb-entries)
(define-ez80-table ez80ed "ED" ez80-ed-entries)
(define-ez80-table ez80dd "DD" ez80-dd-entries)
(define-ez80-table ez80fd "FD" ez80-fd-entries)

(defun ez80-illegal (cpu insn)
  (declare (type ez80 cpu) (type (unsigned-byte 8) insn) (ignore insn))
  (with-isa (ez80) (raise :illegal)))

(define-executor ez80-execute   ez80   :illegal ez80-illegal)
(define-executor ez80cb-execute ez80cb :illegal ez80-illegal)
(define-executor ez80ed-execute ez80ed :illegal ez80-illegal)
(define-executor ez80dd-execute ez80dd :illegal ez80-illegal)
(define-executor ez80fd-execute ez80fd :illegal ez80-illegal)

(define-decoder ez80-decode   ez80)
(define-decoder ez80cb-decode ez80cb)
(define-decoder ez80ed-decode ez80ed)
(define-decoder ez80dd-decode ez80dd)
(define-decoder ez80fd-decode ez80fd)

(defun ez80-reset (cpu pc)
  "Reset eZ80 at PC; ADL defaults to 1 on ez80adl model and 0 on ez80z80 model."
  (declare (type ez80 cpu) (type (unsigned-byte 32) pc))
  (let ((init-adl (with-isa (ez80) (feature-case (:z80-reset 0) (t 1)))))
    (setf (ez80-adl cpu) init-adl
          (ez80-madl cpu) 0
          (ez80-mbase cpu) (if (= init-adl 0) (ldb (byte 8 16) pc) 0)
          (ez80-pc cpu) (logand pc #xFFFFFF)
          (ez80-npc cpu) (logand pc #xFFFFFF)
          (ez80-op-l cpu) init-adl
          (ez80-op-il cpu) init-adl
          (ez80-has-sfx cpu) 0
          (ez80-iff1 cpu) 0
          (ez80-iff2 cpu) 0
          (ez80-im cpu) 0
          (ez80-halt cpu) 0
          (ez80-slp cpu) 0
          (ez80-eidelay cpu) 0
          (ez80-irq cpu) 0
          (ez80-nmi cpu) 0
          (ez80-nmilast cpu) 0
          (ez80-ivec cpu) #xFF
          (ez80-exc cpu) 0))
  nil)

(defun ez80-reset-sys (cpu pc)
  "Reset eZ80 in full system mode (clears I/O space and sets sys-mode=1)."
  (declare (type ez80 cpu) (type (unsigned-byte 32) pc))
  (ez80-reset cpu pc)
  (dotimes (i 65536) (setf (aref (ez80-io cpu) i) 0))
  (setf (ez80-sys-mode cpu) 1)
  nil)

(defun ez80-step (cpu)
  "Execute one eZ80 instruction (serving pending NMI/IRQ, optional .SIS/.LIS/.SIL/.LIL suffix and CB/ED/DD/FD prefix)."
  (declare (type ez80 cpu))
  (with-isa (ez80)
    (when (/= (ez80-exc cpu) 0)
      (return-from ez80-step nil))
    (when (/= (ez80-check-irqs cpu) 0)
      (return-from ez80-step nil))
    (when (or (/= (ez80-halt cpu) 0) (/= (ez80-slp cpu) 0))
      (return-from ez80-step nil))
    (let ((adl (ez80-adl cpu)))
      (setf (ez80-op-l cpu) adl
            (ez80-op-il cpu) adl
            (ez80-has-sfx cpu) 0
            (ez80-npc cpu) (ez80-pc cpu))
      (let ((op (ez80-next-byte cpu)))
        ;; Optional eZ80 mode suffix byte (.SIS=40, .LIS=49, .SIL=52, .LIL=5B)
        (when (or (= op #x40) (= op #x49) (= op #x52) (= op #x5B))
          (ez80-execute cpu op)
          (setq op (ez80-next-byte cpu)))
        (case op
          (#xCB (ez80cb-execute cpu (ez80-next-byte cpu)))
          (#xED (ez80ed-execute cpu (ez80-next-byte cpu)))
          (#xDD (ez80dd-execute cpu (ez80-next-byte cpu)))
          (#xFD (ez80fd-execute cpu (ez80-next-byte cpu)))
          (t (ez80-execute cpu op)))
        (when (= (ez80-exc cpu) 0)
          (setf (ez80-pc cpu) (ez80-npc cpu))
          (case (ez80-eidelay cpu)
            (1 (setf (ez80-eidelay cpu) 2))
            (2 (setf (ez80-eidelay cpu) 0 (ez80-iff1 cpu) 1 (ez80-iff2 cpu) 1)))))))
  nil)

(define-isa-run-loop ez80-run :state ez80 :step ez80-step :stop-pc (ez80-pc cpu) :until (or (/= (ez80-halt cpu) 0) (/= (ez80-slp cpu) 0) (/= (ez80-exc cpu) 0)))

(define-isa-run-loop ez80-run-sys :state ez80 :step ez80-step :stop-pc (ez80-pc cpu) :until (/= (ez80-exc cpu) 0))
