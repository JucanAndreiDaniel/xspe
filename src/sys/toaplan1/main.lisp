;;;; main.lisp - Toaplan 1 arcade board as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.toaplan1.main
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.opl :sys.toaplan1 :run))

(in-package :sys.toaplan1.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a Toaplan 1 68000 P-ROM or TP1! multi-ROM bundle"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)"))

(define-state :packages (:dev.audio.opl :sys.toaplan1) :variables (*state-version*))
(define-state-version 2)          ; 0, 1: states with a YM2151

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun machine-size () (tp1-size))

(define-machine-shell
  :counters (*frames* *insns* (tp1-clock-usec))
  :frame (tp1-run *tp1-stop* *frame-limit* *insn-limit*)
  :boot (apply-options rom-load tp1-power-on)
  :video (present:present-video-mode 320 240 4 3)
  :peek-be16 (tp1-peek16 #xFFFFFE)
  :secondary ("z80" *z80-insns*)
  :pc (hex (m68k-pc *cpu*) 6))

(define-machine-entry)
