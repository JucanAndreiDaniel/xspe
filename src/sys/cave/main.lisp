;;;; main.lisp - CAVE 1st-Generation arcade board as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.cave.main
  (:use :cl :core :lib :isa.m68k :dev.audio.msm6295 :sys.cave :run))

(in-package :sys.cave.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a CAVE 68000 P-ROM or CAVE multi-ROM bundle"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)"))

(define-state :packages (:dev.audio.msm6295 :sys.cave) :variables (*state-version*))
(define-state-version 1)          ; 0: states with a YM2413 and a 16 MHz clock

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (cave-clock-usec))
(defun machine-size () (cave-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (let ((a (logand address #xFFFFFE)))
    (declare (type u32 a))
    (logior (ash (cave-peek16 a) 16)
            (cave-peek16 (wrap 32 (+ a 2))))))

(defun machine-boot ()
  (apply-options)
  (let ((r (rom-load *opt-image*)))
    (when (= r 0) (cave-power-on))
    r))

(defun machine-open ()
  (present:present-video-mode 320 240 4 3)
  0)

(define-machine-frame cave-run *cave-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " pc " (hex (m68k-pc *cpu*) 6))
  nil)

(defmacro cave-rec-summary ()
  (when (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))
    `(when (= *opt-interp* 0) (,(find-symbol "REC-SUMMARY" :rec)))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*)
         ", pc " (hex (m68k-pc *cpu*) 6))
    (say-run-times virtual real-us *frames* *insns*)
    (cave-rec-summary))
  nil)

(define-machine-entry)
