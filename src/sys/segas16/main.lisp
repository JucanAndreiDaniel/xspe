;;;; main.lisp - Sega System 16B arcade board as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.segas16.main
  (:use :cl :core :lib :isa.m68k :isa.z80 :dev.audio.ym2151 :sys.segas16 :run))

(in-package :sys.segas16.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: an S16B bundle (68k + Z80 + tiles + sprites) or raw 68000 Program ROM"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)"))

(define-state :packages (:dev.audio.ym2151 :sys.segas16) :variables (*state-version*))
(define-state-version 1)          ; 0: states without the count of the sound chip's envelopes

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun machine-size () (s16-size))

(define-machine-shell
  :counters (*frames* *insns* (s16-clock-usec))
  :frame (s16-run *s16-stop* *frame-limit* *insn-limit*)
  :boot (apply-options s16-load s16-power-on)
  :video (present:present-video-mode 320 224 4 3)
  :peek-be16 (s16-peek16)
  :instruction-label "68k"
  :secondary ("z80" *z80-insns*)
  :pc (hex (m68k-pc *cpu*) 6))

(define-machine-entry)
