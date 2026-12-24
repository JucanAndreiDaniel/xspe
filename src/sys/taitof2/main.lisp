;;;; main.lisp - Taito F2 arcade board as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.taitof2.main
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.ay8910 :dev.audio.ym2610 :sys.taitof2 :run))

(in-package :sys.taitof2.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a Taito F2 68000 P-ROM or TF2! multi-ROM bundle"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)"))

(define-state :packages (:dev.audio.ay8910 :dev.audio.ym2610 :sys.taitof2) :variables (*state-version*))
(define-state-version 2)          ; 0: without the count of the sound chip's envelopes, 1: without its ADPCM-B's buffer

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (tf2-clock-usec))
(defun machine-size () (tf2-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (let ((a (logand address #xFFFFFE)))
    (declare (type u32 a))
    (logior (ash (tf2-peek16 a) 16)
            (tf2-peek16 (wrap 32 (+ a 2))))))

(defun machine-boot ()
  (apply-options)
  (let ((r (rom-load *opt-image*)))
    (when (= r 0) (tf2-power-on))
    r))

(defun machine-open ()
  (present:present-video-mode 320 224 4 3)
  0)

(define-machine-frame tf2-run *tf2-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " z80 " (udec *z80-insns*) " pc " (hex (m68k-pc *cpu*) 6))
  nil)

(defmacro tf2-rec-summary ()
  (when (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))
    `(when (= *opt-interp* 0) (,(find-symbol "REC-SUMMARY" :rec)))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", z80 " (udec *z80-insns*)
         ", frames " (udec *frames*) ", pc " (hex (m68k-pc *cpu*) 6))
    (say-run-times virtual real-us *frames* *insns*)
    (tf2-rec-summary))
  nil)

(define-machine-entry)
