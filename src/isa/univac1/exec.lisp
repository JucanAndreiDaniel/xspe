;;;; exec.lisp - the UNIVAC I as a guest: the decoder, the cycle, the run.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (univac1-reset cpu)       CC = 0 ([U1-M54] PDF p11: "the machine starts at cell 000")
;;;;   (univac1-step cpu)        one instruction: a fetch first when a pair starts
;;;;   (univac1-run cpu max)     steps until a stop, or MAX steps -> the steps that ran
;;;;
;;;; The cycle ([U1-M54] PDF p11 and p63): alpha and beta take the word at CC
;;;; into CR and add 1 to CC; gamma runs the left instruction and delta the
;;;; right one. After a pair with an overflow, alpha and beta take word 000
;;;; and keep CC ("If the overflow occurs at gamma, the machine executes
;;;; delta first"). HALF: 0 a fetch is next, 1 the left instruction, 2 the
;;;; right one. A stop keeps HALF, so the stopped instruction is the next.

(in-package :isa.univac1)

(defun univac1-illegal (cpu insn)
  "a first character that is no instruction: a stop"
  (declare (type univac cpu) (type (unsigned-byte 64) insn))
  (with-isa (univac1) (raise :illegal :address insn))
  nil)

(define-decoder univac1-decode univac1)
(define-index-executor univac1-execute univac1 :illegal univac1-illegal)

(defun univac1-reset (cpu)
  (declare (type univac cpu))
  (setf (univac-cc cpu) 0 (univac-half cpu) 0 (univac-ovf cpu) 0 (univac-ovfetch cpu) 0
        (univac-bp-resume cpu) 0 (univac-exc cpu) +exc-none+)
  nil)

(defun univac1-step (cpu)
  (declare (type univac cpu))
  (when (= (univac-half cpu) 0)
    (if (= (univac-ovfetch cpu) 1)
        (progn (u1-load cpu (univac-cr cpu) 0) (setf (univac-ovfetch cpu) 0))
        (progn (u1-load cpu (univac-cr cpu) (univac-cc cpu))
               (setf (univac-cc cpu) (mod (+ (univac-cc cpu) 1) 1000))))
    (setf (univac-half cpu) 1))
  (let ((insn 0) (at (if (= (univac-half cpu) 1) 0 6)))
    (declare (type (unsigned-byte 64) insn) (type (unsigned-byte 8) at))
    (dotimes (i 6) (setq insn (+ (* insn 64) (aref (univac-cr cpu) (+ at i)))))
    (when (/= (u1-check-word-parity cpu (univac-cr cpu) insn) 0)
      (univac1-execute cpu (univac1-decode insn) insn))
    (when (= (univac-exc cpu) +exc-none+)
      (if (and (/= (univac-sys-mode cpu) 0) (/= (univac-sw-one-op cpu) 0))
          (setf (univac-exc cpu) +exc-one-op+ (univac-bad cpu) insn)
          (if (= (univac-half cpu) 1)
              (setf (univac-half cpu) 2)
              (progn (setf (univac-half cpu) 0)
                     (when (= (univac-ovf cpu) 1)
                       (setf (univac-ovf cpu) 0 (univac-ovfetch cpu) 1)))))))
  nil)

(define-isa-run-loop univac1-run :state univac :step univac1-step :max-type (unsigned-byte 64) :until (/= (univac-exc cpu) +exc-none+) :count-when (= (univac-exc cpu) +exc-none+))
