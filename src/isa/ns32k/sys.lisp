;;;; sys.lisp - NS32016/NS32032/NS32532 system control: external IRQ/NMI, system reset & IDT helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NS32KPRM] Series 32000 Instruction Set Reference & NS32532 Exceptions / Interrupt Dispatch Table.

(in-package :isa.ns32k)

(defun ns32k-raise-irq (cpu &optional (vec 0))
  "Assert maskable external interrupt (VEC=0 non-vectored IDT slot 0, or 16..255 vectored)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) vec))
  (setf (ns32k-irq-pend cpu) 1
        (ns32k-irq-vec cpu) vec)
  0)

(defun ns32k-clear-irq (cpu)
  "Deassert pending maskable external interrupt."
  (declare (type ns32k-cpu cpu))
  (setf (ns32k-irq-pend cpu) 0)
  0)

(defun ns32k-raise-nmi (cpu)
  "Assert non-maskable interrupt (IDT slot 1, ignores PSR.I)."
  (declare (type ns32k-cpu cpu))
  (setf (ns32k-nmi-pend cpu) 1)
  0)

(defmacro define-ns32k-irq-model (m)
  (let ((chk (ns32k-sym m 'check-irqs))
        (del (ns32k-sym m 'deliver-sys-exc)))
    `(defun ,chk (cpu)
       "Poll NMI (slot 1) and maskable INT (when PSR.I=1); deliver via IDT if pending -> 1, else 0."
       (declare (type ns32k-cpu cpu))
       (cond
         ((/= (ns32k-nmi-pend cpu) 0)
          (setf (ns32k-nmi-pend cpu) 0
                (ns32k-npc cpu) (ns32k-pc cpu))
          (,del cpu +exc-nmi+)
          1)
         ((and (/= (ns32k-irq-pend cpu) 0) (ns32k-flag-p cpu +psr-i+))
          (setf (ns32k-irq-pend cpu) 0
                (ns32k-npc cpu) (ns32k-pc cpu))
          (,del cpu +exc-int+)
          1)
         (t 0)))))

(defmacro define-ns32k-irqs ()
  `(progn ,@(mapcar (lambda (m) `(define-ns32k-irq-model ,m)) (ns32k-models))))
(define-ns32k-irqs)

(defun ns32k-reset-sys (cpu pc isp intbase)
  "Reset NS32000 CPU into Supervisor system mode (PSR=0, SP0=ISP, INTBASE, MMU disabled, TLB flushed)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) pc isp intbase))
  (ns32k-reset cpu pc isp)
  (ns32k-tlb-flush-all cpu)
  (setf (ns32k-sys-mode cpu) 1
        (ns32k-intbase cpu) (n32 intbase)
        (ns32k-irq-pend cpu) 0
        (ns32k-irq-vec cpu) 0
        (ns32k-nmi-pend cpu) 0
        (ns32k-eoi-count cpu) 0
        (ns32k-cinv-cnt cpu) 0)
  0)
