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

(defun machine-size () (cave-size))

(define-machine-shell
  :counters (*frames* *insns* (cave-clock-usec))
  :frame (cave-run *cave-stop* *frame-limit* *insn-limit*)
  :boot (apply-options rom-load cave-power-on)
  :video (present:present-video-mode 320 240 4 3)
  :peek-be16 (cave-peek16 #xFFFFFE)
  :pc (hex (m68k-pc *cpu*) 6))

(define-machine-entry)
