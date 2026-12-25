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

(defun machine-size () (tf2-size))

(define-machine-shell
  :counters (*frames* *insns* (tf2-clock-usec))
  :frame (tf2-run *tf2-stop* *frame-limit* *insn-limit*)
  :boot (apply-options rom-load tf2-power-on)
  :video (present:present-video-mode 320 224 4 3)
  :peek-be16 (tf2-peek16 #xFFFFFE)
  :secondary ("z80" *z80-insns*)
  :pc (hex (m68k-pc *cpu*) 6))

(define-machine-entry)
