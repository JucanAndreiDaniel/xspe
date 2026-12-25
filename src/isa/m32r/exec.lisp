;;;; exec.lisp - M32R/M32RX/M32R2 executor, decoder, parallel packet step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFM32Rs. One step fetches the big-endian
;;;; 16-bit halfword at PC:
;;;;   - 4-byte aligned PC with bit 15 = 1: single 32-bit instruction, npc = pc + 4.
;;;;   - 4-byte aligned PC with bit 15 = 0 and right halfword bit 15 = 1:
;;;;     parallel 16+16 packet (hw0 || (hw1 & #x7FFF)), both reading pre-packet
;;;;     state before committing writes, npc = pc + 4.
;;;;   - Otherwise: single sequential 16-bit instruction, npc = pc + 2.
;;;; If no exception is pending, npc commits to pc.

(in-package :isa.m32r)

(defun m32r-illegal (cpu insn)
  (declare (type m32r cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (m32r) (raise :illegal)))

(define-executor m32r-execute m32r :illegal m32r-illegal)
(define-decoder m32r-decode m32r)

(defun m32r-fetch16 (addr)
  "Fetch big-endian 16-bit instruction halfword at byte address ADDR."
  (declare (type (unsigned-byte 32) addr))
  (with-isa (m32r) (mem 16 addr)))

;;; ---- zero-allocation parallel 16+16 packet scratch state ------------------

(defvar *m32r-par-pre* (make-m32r))
(defvar *m32r-par-tmp* (make-m32r))
(declaim (type m32r *m32r-par-pre* *m32r-par-tmp*))

(defun m32r-copy-state (dst src)
  (declare (type m32r dst src))
  (dotimes (i 16)
    (setf (aref (m32r-r dst) i) (aref (m32r-r src) i)))
  (setf (m32r-a0 dst) (m32r-a0 src)
        (m32r-a1 dst) (m32r-a1 src)
        (m32r-psw dst) (m32r-psw src)
        (m32r-bbpsw dst) (m32r-bbpsw src)
        (m32r-spi dst) (m32r-spi src)
        (m32r-spu dst) (m32r-spu src)
        (m32r-evb dst) (m32r-evb src)
        (m32r-bpc dst) (m32r-bpc src)
        (m32r-bbpc dst) (m32r-bbpc src)
        (m32r-lock dst) (m32r-lock src)
        (m32r-pc dst) (m32r-pc src)
        (m32r-npc dst) (m32r-npc src)
        (m32r-exc dst) (m32r-exc src)
        (m32r-trap-vec dst) (m32r-trap-vec src))
  nil)

(defun m32r-merge-diff (dst pre tmp)
  "Apply every state field modified in TMP relative to PRE onto DST."
  (declare (type m32r dst pre tmp))
  (dotimes (i 16)
    (let ((v (aref (m32r-r tmp) i)))
      (when (/= v (aref (m32r-r pre) i))
        (setf (aref (m32r-r dst) i) v))))
  (when (/= (m32r-a0 tmp) (m32r-a0 pre)) (setf (m32r-a0 dst) (m32r-a0 tmp)))
  (when (/= (m32r-a1 tmp) (m32r-a1 pre)) (setf (m32r-a1 dst) (m32r-a1 tmp)))
  (when (/= (m32r-psw tmp) (m32r-psw pre)) (setf (m32r-psw dst) (m32r-psw tmp)))
  (when (/= (m32r-bbpsw tmp) (m32r-bbpsw pre)) (setf (m32r-bbpsw dst) (m32r-bbpsw tmp)))
  (when (/= (m32r-spi tmp) (m32r-spi pre)) (setf (m32r-spi dst) (m32r-spi tmp)))
  (when (/= (m32r-spu tmp) (m32r-spu pre)) (setf (m32r-spu dst) (m32r-spu tmp)))
  (when (/= (m32r-evb tmp) (m32r-evb pre)) (setf (m32r-evb dst) (m32r-evb tmp)))
  (when (/= (m32r-bpc tmp) (m32r-bpc pre)) (setf (m32r-bpc dst) (m32r-bpc tmp)))
  (when (/= (m32r-bbpc tmp) (m32r-bbpc pre)) (setf (m32r-bbpc dst) (m32r-bbpc tmp)))
  (when (/= (m32r-lock tmp) (m32r-lock pre)) (setf (m32r-lock dst) (m32r-lock tmp)))
  (when (/= (m32r-npc tmp) (m32r-npc pre)) (setf (m32r-npc dst) (m32r-npc tmp)))
  (when (/= (m32r-exc tmp) (m32r-exc pre)) (setf (m32r-exc dst) (m32r-exc tmp)))
  (when (/= (m32r-trap-vec tmp) (m32r-trap-vec pre)) (setf (m32r-trap-vec dst) (m32r-trap-vec tmp)))
  nil)

(defun m32r-step-parallel (cpu hw0 hw1)
  "Execute parallel 16+16 packet (HW0 || HW1) reading inputs from pre-packet state."
  (declare (type m32r cpu) (type (unsigned-byte 16) hw0 hw1))
  (let ((pre *m32r-par-pre*)
        (tmp *m32r-par-tmp*))
    (setf (m32r-npc cpu) (wrap 32 (+ (m32r-pc cpu) 4)))
    (m32r-copy-state pre cpu)
    (m32r-copy-state tmp cpu)
    (m32r-execute cpu (ash hw0 16))
    (when (= (m32r-exc cpu) 0)
      (m32r-execute tmp (ash hw1 16))
      (m32r-merge-diff cpu pre tmp)))
  nil)

(defun m32r-step (cpu)
  (declare (type m32r cpu))
  (let* ((pc (m32r-pc cpu))
         (hw0 (m32r-fetch16 pc)))
    (cond
      ((and (= (logand pc 3) 0) (/= (logand hw0 #x8000) 0))
       (let ((insn (logior (ash hw0 16) (m32r-fetch16 (wrap 32 (+ pc 2))))))
         (setf (m32r-npc cpu) (wrap 32 (+ pc 4)))
         (m32r-execute cpu insn)))
      ((= (logand pc 3) 0)
       (let ((hw1 (m32r-fetch16 (wrap 32 (+ pc 2)))))
         (if (/= (logand hw1 #x8000) 0)
             (m32r-step-parallel cpu hw0 (logand hw1 #x7FFF))
             (progn
               (setf (m32r-npc cpu) (wrap 32 (+ pc 2)))
               (m32r-execute cpu (ash hw0 16))))))
      (t
       (setf (m32r-npc cpu) (wrap 32 (+ pc 2)))
       (m32r-execute cpu (ash (logand hw0 #x7FFF) 16))))
    (when (= (m32r-exc cpu) 0)
      (setf (m32r-pc cpu) (m32r-npc cpu))))
  nil)

(define-isa-run-loop m32r-run :state m32r :step m32r-step :stop-pc (m32r-pc cpu) :until (/= (m32r-exc cpu) 0))
