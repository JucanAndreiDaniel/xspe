;;;; exec.lisp - the AGC as a guest: the executor, decoder, step, run, GOJAM and the RUPT of a machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (agc-execute cpu word)    the 17-bit decoded WORD (RAW, EXT, B)
;;;;   (agc-decode word)         its index in the table
;;;;   (agc-step cpu)            the instruction in B, then the fetch of the
;;;;                             next word from Z (unless it gave B itself)
;;;;   (agc-run cpu stop max)    steps until the instruction in B is at STOP,
;;;;                             an exception, or MAX steps -> the steps that ran
;;;;   (agc-reset cpu)           GOJAM: c(Q) = b(Z), the next instruction from
;;;;                             4000 ([M9] p.25, RSTRT p.31); the extracode
;;;;                             switch, INHINT and the interrupt state cleared
;;;;                             ([VAGC], a secondary source)
;;;;   (agc-interrupt cpu vec)   a RUPT to VEC (4004 + 4n), when one can occur
;;;;                             ([M9] p.21): no RUPT since the last RESUME, no
;;;;                             INHINT since the last RELINT, no overflow in A,
;;;;                             the extracode switch off, and B is not a fetched
;;;;                             RELINT, INHINT or EXTEND -> 1, else 0. 3 MCT.
;;;;                             A machine calls it between steps.

(in-package :isa.agc)

(defun agc-illegal (cpu insn)
  "no word is undefined: every 17-bit word decodes (the decoder's default)"
  (declare (type agc cpu) (type (unsigned-byte 17) insn) (ignore cpu insn))
  nil)

(define-executor agc-execute agc :illegal agc-illegal)
(define-decoder agc-decode agc)

(defun agc-step (cpu)
  (declare (type agc cpu))
  (with-isa (agc)
    (setf (agc-fetched cpu) 0)
    (agc-execute cpu (logior (ash (agc-raw cpu) 16) (ash (agc-ext cpu) 15) (logand (agc-b cpu) #x7FFF)))
    (when (and (= (agc-exc cpu) +exc-none+) (= (agc-fetched cpu) 0))
      ;; the fetch at the end of each sequence: B <- c(Z), Z <- Z+1
      (step-end)
      (setf (agc-b cpu) (correct (agc-read cpu (logand (agc-s cpu) #o7777)))
            (agc-z cpu) (wrap 16 (+ (agc-s cpu) 1))
            (agc-raw cpu) 1)))
  nil)

(define-isa-run-loop agc-run :state agc :step agc-step :stop-pc (agc-s cpu) :stop-type (unsigned-byte 16) :max-type (unsigned-byte 64) :until (/= (agc-exc cpu) +exc-none+) :count-when (= (agc-exc cpu) +exc-none+))

(defun agc-reset (cpu)
  (declare (type agc cpu))
  (setf (agc-q cpu) (agc-z cpu)
        (agc-ext cpu) 0
        (agc-inhint cpu) 0
        (agc-irupt cpu) 0
        (agc-exc cpu) +exc-none+)
  (take #o4000 (agc-read cpu #o4000) 1)
  nil)

(defun agc-interrupt (cpu vector)
  (declare (type agc cpu) (type (unsigned-byte 16) vector))
  (let ((b (logand (agc-b cpu) #x7FFF)))
    (if (and (= (agc-irupt cpu) 0) (= (agc-inhint cpu) 0) (= (agc-ext cpu) 0)
             (= (ovf16 (agc-a cpu)) 0)
             (not (and (= (agc-raw cpu) 1) (or (= b 3) (= b 4) (= b 6)))))
        (progn
          (agc-rupt cpu (agc-z cpu) b vector)
          (setf (agc-mct cpu) (+ (agc-mct cpu) 3))
          1)
        0)))
