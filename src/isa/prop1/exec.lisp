;;;; exec.lisp - the Propeller 1 cog as a guest: the executor, the step with its pipeline, the boot of a cog.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (prop1-step cpu)            the instruction in IR: its effects, then the
;;;;                               fetch of the next one, then its write into
;;;;                               D, then CNT advanced by its clocks
;;;;   (prop1-run cpu stop max)    steps until PC is STOP, an exception, or MAX
;;;;                               steps -> the steps that ran
;;;;   (prop1-boot cpu addr par)   a cog's start ([P1MAN] p.23): $000-$1EF from
;;;;                               the hub's longs at ADDR, $1F0-$1FF cleared,
;;;;                               PAR, PC = 0

(in-package :isa.prop1)

(defun prop1-illegal (cpu insn)
  "the opcodes that no row has (000100 to 000111: MUL, MULS, ENC and ONES, \"future\" in [P1DS] 6.4)"
  (declare (type prop1 cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (setf (prop1-exc cpu) +exc-refused+)
  nil)

(define-executor prop1-execute prop1 :illegal prop1-illegal)
(define-decoder prop1-decode prop1)

(defun prop1-step (cpu)
  (declare (type prop1 cpu))
  (with-isa (prop1)
    (setf (prop1-wben cpu) 0 (prop1-taken cpu) 0
          (prop1-npc cpu) (logand (+ (prop1-pc cpu) 1) #x1FF))
    (prop1-execute cpu (prop1-ir cpu))
    (when (= (prop1-exc cpu) +exc-none+)
      (let ((next (aref (prop1-ram cpu) (prop1-npc cpu))))
        (declare (type (unsigned-byte 32) next))
        (when (= (prop1-wben cpu) 1)
          (let ((a (prop1-wbaddr cpu)) (v (prop1-wbval cpu)))
            (setf (aref (prop1-ram cpu) a) v)
            (when (= a +phsa+) (setf (prop1-phsa cpu) v))
            (when (= a +phsb+) (setf (prop1-phsb cpu) v))))
        (setf (prop1-cnt cpu) (wrap 32 (+ (prop1-cnt cpu) (prop1-clocks cpu)))
              (prop1-ir cpu) next
              (prop1-steps cpu) (+ (prop1-steps cpu) 1))
        (step-end))))
  nil)

(define-isa-run-loop prop1-run :state prop1 :step prop1-step :stop-pc (prop1-pc cpu) :max-type (unsigned-byte 64) :until (/= (prop1-exc cpu) +exc-none+) :count-when (= (prop1-exc cpu) +exc-none+))

(defun prop1-boot (cpu addr par)
  (declare (type prop1 cpu) (type (unsigned-byte 32) addr par))
  (let ((mem (prop1-hub-mem (prop1-hub cpu))))
    (dotimes (i 496)
      (let ((a (logand (+ addr (* 4 i)) #xFFFF)))
        (setf (aref (prop1-ram cpu) i)
              (logior (aref mem a) (ash (aref mem (logand (+ a 1) #xFFFF)) 8)
                      (ash (aref mem (logand (+ a 2) #xFFFF)) 16) (ash (aref mem (logand (+ a 3) #xFFFF)) 24)))))
    (dotimes (i 16) (setf (aref (prop1-ram cpu) (+ 496 i)) 0)))
  (setf (prop1-par cpu) par (prop1-pc cpu) 0 (prop1-ir cpu) (aref (prop1-ram cpu) 0)
        (prop1-exc cpu) +exc-none+ (prop1-phsa cpu) 0 (prop1-phsb cpu) 0)
  nil)
