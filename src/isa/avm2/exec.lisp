;;;; exec.lisp - AVM2 executor, decoder, instruction length, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.avm2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (let ((missing (remove-if (lambda (r) (member (avm2-op-mnemonic r) *avm2-defined*)) (avm2-optab))))
    (when missing
      (error "AVM2 optab rows without DEFAVM2: ~{~(~A~)~^ ~}" (mapcar #'avm2-op-mnemonic missing))))

  (defun avm2-opcodes-of (shape)
    (loop for r in (avm2-optab)
          when (eq (avm2-op-ops r) shape)
            collect (avm2-op-opcode r))))

(defun avm2-illegal (cpu insn)
  (declare (type avm2 cpu) (ignore insn))
  (with-isa (avm2) (raise :illegal :address (avm2-pc cpu))))

(define-executor avm2-execute avm2 :illegal avm2-illegal)
(define-decoder avm2-decode avm2)

(defmacro define-avm2-length ()
  `(defun avm2-insn-length (cpu)
     (declare (type avm2 cpu))
     (with-isa (avm2)
       (let* ((pc (insn-pc))
              (op (mem 8 pc)))
         (declare (type (unsigned-byte 32) pc) (type (unsigned-byte 8) op))
         (case op
           (,(avm2-opcodes-of :none) 1)
           (,(append (avm2-opcodes-of :u8) (avm2-opcodes-of :s8)) 2)
           (,(avm2-opcodes-of :s24) 4)
           (,(avm2-opcodes-of :u30)
            (op-u30-at (+ pc 1))
            (wrap 32 (- *abc-pos* pc)))
           (,(avm2-opcodes-of :u30x2)
            (op-u30-at (+ pc 1))
            (op-u30-at *abc-pos*)
            (wrap 32 (- *abc-pos* pc)))
           (,(avm2-opcodes-of :debug)
            (op-u30-at (+ pc 2))
            (op-u30-at (+ *abc-pos* 1))
            (wrap 32 (- *abc-pos* pc)))
           (,(avm2-opcodes-of :switch)
            (let ((cnt (op-u30-at (+ pc 4))))
              (wrap 32 (+ (- *abc-pos* pc) (* 3 (+ 1 cnt))))))
           (otherwise 1))))))

(define-avm2-length)

(defun avm2-step (cpu)
  (declare (type avm2 cpu))
  (with-isa (avm2)
    (let ((pc (insn-pc))
          (cend (avm2-cend cpu)))
      (declare (type (unsigned-byte 32) pc cend))
      (if (>= pc cend)
          (avm2-leave-frame cpu +t-undef+ 0)
          (let ((op (mem 8 pc))
                (len (avm2-insn-length cpu)))
            (step-begin len)
            (avm2-execute cpu op)
            (if (= (avm2-exc cpu) 0)
                (step-end)
                (avm2-deliver cpu))))))
  nil)

(define-isa-run-loop avm2-run :state avm2 :step avm2-step :until (or (/= (avm2-halt cpu) +halt-run+) (/= (avm2-exc cpu) 0)))
