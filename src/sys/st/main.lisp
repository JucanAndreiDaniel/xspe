;;;; main.lisp - the Atari ST as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.st.main
  (:use :cl :core :lib :isa.m68k :sys.st :run))

(in-package :sys.st.main)

(declaim (type u64 *opt-hash* *opt-entry* *opt-ram*)
         (type u32 *opt-tos*))
(defparameter *opt-hash* 0)
(defparameter *opt-entry* 0)
(defparameter *opt-ram* 1024)
(defparameter *opt-tos* arg-none)

(define-machine-options "IMAGE: an Atari ST GEMDOS .PRG/.TOS executable or flat 68000 binary"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)")
  (:number "--entry" *opt-entry* "ADDR" "override start address in decimal (default 0: from GEMDOS header)")
  (:number "--ram" *opt-ram* "KIB" "ST RAM size in KiB: 512, 1024, 2048 or 4096 (default 1024)")
  (:path "--tos" *opt-tos* "FILE" "optional 192 KiB or 256 KiB TOS ROM image"))

;; Version 1 has the YM2149's state where the states before it have its registers alone
(define-state :packages (:dev.audio.ay8910 :sys.st) :variables (*state-version*))
(define-state-version 1)

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (st-clock-usec))
(defun machine-size () (st-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec) :loaded ((apply-options)))

(defun machine-peek (address)
  "big-endian 32-bit peek at ADDRESS in 24-bit Atari ST space"
  (declare (type u32 address))
  (let ((a (logand address #xFFFFFF)))
    (declare (type u32 a))
    (logior (ash (st-peek16 a) 16)
            (st-peek16 (logand (+ a 2) #xFFFFFF)))))

(defun machine-boot ()
  (apply-options)
  (setq *ram-size*
        (cond ((>= *opt-ram* 4096) #x00400000)
              ((>= *opt-ram* 2048) #x00200000)
              ((>= *opt-ram* 1024) #x00100000)
              (t #x00080000)))
  (dotimes (i *ram-size*) (mem-write 8 (+ +ram+ i) 0))
  (setq *rom-size* 0)
  (let ((r 0))
    (declare (type s32 r))
    (when (/= *opt-tos* arg-none)
      (setq r (tos-load *opt-tos*)))
    (when (and (= r 0) (/= *opt-image* arg-none))
      (setq r (prg-load *opt-image*)))
    (when (= r 0)
      (when (and (/= *opt-entry* 0) (< *opt-entry* *ram-size*))
        (setq *prg-entry* *opt-entry*))
      (st-power-on 0))
    r))

(defun machine-open ()
  (present:present-video-mode 640 400 4 3)
  0)

(define-machine-frame st-run *st-stop* *frame-limit* *insn-limit*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " line " (udec *scanline*) " pc " (hex (m68k-pc *cpu*) 6))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", cycles " (udec *cycles*)
         ", frames " (udec *frames*) ", pc " (hex (m68k-pc *cpu*) 6)
         ", mode " (udec *vid-mode*) ", berr " (udec *bus-errors*))
    (say-run-times virtual real-us *frames* *insns*))
  nil)

(define-machine-entry)
