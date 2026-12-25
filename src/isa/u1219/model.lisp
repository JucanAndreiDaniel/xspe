;;;; model.lisp - the models of the UNIVAC 1219: one, the u1219, its own ISA on the state U1219.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PX3943] is the primary source; [PX5010] (the 1219B) agrees with it
;;;; where both were read. The family has one model now. A later model
;;;; (the 1219B's 16 channels, a memory of another size) is a file of
;;;; model/ and a feature here, never a test at run time.
;;;;
;;;; Properties:
;;;;
;;;;   :words   the words of main memory in the museum's machine that
;;;;            [U1219-SE] describes (40K, memory.rs). The description
;;;;            gives each of the 2^16 addresses a word (README.md,
;;;;            "Memory"); this is a fact for a machine, not a limit.
;;;;   :channels  the I/O channels, 8 or 16 ([PX3943] 1.5e.1: "16 input and
;;;;            16 output channels"; Table 1.5-1 gives the control words of
;;;;            channels 8 to 15 "for computers equipped with 16"). An I/O
;;;;            instruction with k at or past it is refused.

(in-package :isa.u1219)

(define-isa-model-accessors u1219 :role :cpu :with-model nil :prop t)

;; a model's ISA: its DEFMODEL and its DEFISA. The instruction is the 18-bit word at P.
(defmacro defu1219 (name &rest props)
  `(progn
     (defmodel ,name :family u1219 ,@props)
     (defisa ,name :width 18 :endian :big :state u1219
       :doc ,(format nil "UNIVAC 1219, the model ~(~A~)" name))))
