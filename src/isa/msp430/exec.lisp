;;;; exec.lisp - TI MSP430 / MSP430X guest executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.msp430)

(defun msp430-illegal (cpu insn)
  (declare (type msp430 cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (msp430) (raise :illegal)))

(define-executor msp430-execute msp430 :illegal msp430-illegal)
(define-decoder msp430-decode msp430)

(defun msp430-fetch16 (addr)
  "Fetch 16-bit little-endian instruction word at ADDR."
  (declare (type (unsigned-byte 32) addr))
  (msp430-load 16 (msp430-addr-mask addr)))

(defun msp430-reset-pc (cpu addr)
  "Set PC and R0 to ADDR, clear extension latch and exception state."
  (declare (type msp430 cpu) (type (unsigned-byte 32) addr))
  (let ((a (logand (msp430-addr-mask addr) #xFFFFE)))
    (setf (msp430-pc cpu) a
          (msp430-npc cpu) a
          (aref (msp430-r cpu) 0) a
          (msp430-ext-active cpu) 0
          (msp430-ext-al cpu) 1
          (msp430-ext-srxt cpu) 0
          (msp430-ext-dsxt cpu) 0
          (msp430-exc cpu) 0))
  nil)

(defun msp430-step (cpu)
  (declare (type msp430 cpu))
  (with-isa (msp430)
    (let* ((pc (msp430-addr-mask (msp430-pc cpu)))
           (insn (msp430-fetch16 pc))
           (was-ext (msp430-ext-active cpu))
           (next (msp430-addr-mask (+ pc 2))))
      (setf (msp430-npc cpu) next
            (aref (msp430-r cpu) 0) next)
      (msp430-execute cpu insn)
      (when (/= was-ext 0)
        (setf (msp430-ext-active cpu) 0
              (msp430-ext-al cpu) 1
              (msp430-ext-srxt cpu) 0
              (msp430-ext-dsxt cpu) 0))
      (when (= (msp430-exc cpu) 0)
        (let ((final-pc (logand (msp430-addr-mask (msp430-npc cpu)) #xFFFFE)))
          (setf (msp430-pc cpu) final-pc
                (aref (msp430-r cpu) 0) final-pc))))))

(define-isa-run-loop msp430-run :state msp430 :step msp430-step :stop-pc (msp430-pc cpu) :mask-stop (msp430-addr-mask stop) :until (/= (msp430-exc cpu) 0))
