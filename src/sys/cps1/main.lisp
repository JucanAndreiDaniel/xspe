;;;; main.lisp - CPS-1 arcade board as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.cps1.main
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.ym2151 :dev.audio.msm6295 :sys.cps1 :run))

(in-package :sys.cps1.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a CPS1 bundle (68k + Z80 + GFX + ADPCM) or raw 68000 Program ROM"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)"))

(define-state :packages (:dev.audio.ym2151 :dev.audio.msm6295 :sys.cps1) :variables (*state-version*))
(define-state-version 1)          ; 0: states without the count of the sound chip's envelopes

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun machine-size () (cps1-size))

(define-machine-shell
  :counters (*frames* *insns* (cps1-clock-usec))
  :frame (cps1-run *cps-stop* *frame-limit* *insn-limit*)
  :boot (apply-options cps-load cps1-power-on)
  :video (present:present-video-mode 384 224 4 3)
  :peek-be16 (cps-peek16)
  :instruction-label "68k"
  :secondary ("z80" *z80-insns*)
  :pc (hex (m68k-pc *cpu*) 6))

(define-machine-entry)
