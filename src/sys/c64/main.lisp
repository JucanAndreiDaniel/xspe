;;;; main.lisp - the Commodore 64 as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.c64.main
  (:use :cl :core :lib :isa.m6502 :sys.c64 :run))

(in-package :sys.c64.main)

(declaim (type u64 *opt-hash* *opt-entry*)
         (type u32 *opt-basic* *opt-kernal* *opt-chargen*))
(defparameter *opt-hash* 0)
(defparameter *opt-entry* 0)
(defparameter *opt-basic* arg-none)
(defparameter *opt-kernal* arg-none)
(defparameter *opt-chargen* arg-none)

(define-machine-options "IMAGE: a C64 PRG file (.prg: 2-byte load address + payload)"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)")
  (:number "--entry" *opt-entry* "ADDR" "override PRG start address in decimal (default 0: auto from SYS or load address)")
  (:path "--basic" *opt-basic* "FILE" "optional 8 KiB BASIC ROM")
  (:path "--kernal" *opt-kernal* "FILE" "optional 8 KiB KERNAL ROM")
  (:path "--chargen" *opt-chargen* "FILE" "optional 4 KiB Character ROM"))

;; Version 1 has the SID's state, which the states before it lack
(define-state :packages (:dev.audio.sid :sys.c64) :variables (*state-version*))
(define-state-version 1)

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (c64-clock-usec))
(defun machine-size () (c64-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec) :loaded ((apply-options)))

(defun machine-peek (address)
  "little-endian 32-bit peek at ADDRESS in 64 KiB C64 space"
  (declare (type u32 address))
  (let ((a (logand address #xFFFF)))
    (declare (type u16 a))
    (logior (c64-peek8 a)
            (ash (c64-peek8 (wrap 16 (+ a 1))) 8)
            (ash (c64-peek8 (wrap 16 (+ a 2))) 16)
            (ash (c64-peek8 (wrap 16 (+ a 3))) 24))))

(defun machine-boot ()
  (apply-options)
  (dotimes (i #x10000) (mem-write 8 (+ +ram+ i) 0))
  (let ((r (prg-load *opt-image*)))
    (when (and (= r 0) (/= *opt-basic* arg-none)) (setq r (basic-load *opt-basic*)))
    (when (and (= r 0) (/= *opt-kernal* arg-none)) (setq r (kernal-load *opt-kernal*)))
    (when (and (= r 0) (/= *opt-chargen* arg-none)) (setq r (chargen-load *opt-chargen*)))
    (when (= r 0)
      (when (and (/= *opt-entry* 0) (<= *opt-entry* #xFFFF))
        (setq *prg-entry* *opt-entry*))
      (c64-power-on 0))
    r))

(defun machine-open ()
  (present:present-video-mode 384 272 4 3)
  0)

(define-machine-frame c64-run *c64-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " raster " (udec *raster-line*) " pc " (hex (m6502-pc *cpu*) 4))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", cycles " (udec *cycles*)
         ", frames " (udec *frames*) ", pc " (hex (m6502-pc *cpu*) 4)
         ", pla " (hex (c64-pla-bits) 1))
    (say-run-times virtual real-us *frames* *insns*))
  nil)

(define-machine-entry)
