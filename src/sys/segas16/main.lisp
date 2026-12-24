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

(defun virtual-usec () (s16-clock-usec))
(defun machine-size () (s16-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  "big-endian 32-bit peek at ADDRESS in 68000 24-bit space"
  (declare (type u32 address))
  (logior (ash (s16-peek16 address) 16)
          (s16-peek16 (wrap 32 (+ address 2)))))

(defun machine-boot ()
  (apply-options)
  (let ((r (s16-load *opt-image*)))
    (when (= r 0) (s16-power-on))
    r))

(defun machine-open ()
  (present:present-video-mode 320 224 4 3)
  0)

(define-machine-frame s16-run *s16-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " z80 " (udec *z80-insns*) " pc " (hex (m68k-pc *cpu*) 6))
  nil)

(defmacro s16-rec-summary ()
  (when (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))
    `(when (= *opt-interp* 0) (,(find-symbol "REC-SUMMARY" :rec)))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: 68k " (udec *insns*) ", z80 " (udec *z80-insns*)
         ", frames " (udec *frames*) ", pc " (hex (m68k-pc *cpu*) 6))
    (say-run-times virtual real-us *frames* *insns*)
    (s16-rec-summary))
  nil)

(define-machine-entry)
