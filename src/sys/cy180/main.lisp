;;;; main.lisp - CDC Cyber 180 Virtual State executable kit: segmented PVA MMU, console I/O and hex loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.cy180.main
  (:use :cl :core :lib :isa.cy180 :sys.cy180 :run)
  (:shadowing-import-from :sys.cy180 #:cy180-step-sys #:cy180-run-sys))

(in-package :sys.cy180.main)

(declaim (type u32 *opt-ring* *opt-seg* *opt-start* *opt-mon* *opt-input* *opt-dump*))
(defparameter *opt-ring* 1)
(defparameter *opt-seg* 0)
(defparameter *opt-start* 0)
(defparameter *opt-mon* 1)
(defparameter *opt-input* arg-none)
(defparameter *opt-dump* #xFFFFFFFF)

(define-machine-options "IMAGE: a Cyber 180 virtual-state hex image (big-endian bytes/halfwords/words, \"@SEG:OFF\" origins, \"#\" comments)"
  (:number "--ring" *opt-ring* "R" "initial execution ring 1..15 (default 1)" :range (1 15))
  (:number "--seg" *opt-seg* "S" "initial code segment 0..63 (default 0)" :range (0 63))
  (:number "--start" *opt-start* "OFF" "initial byte offset within --seg (default 0)" :range (0 65534))
  (:number "--mon" *opt-mon* "0|1" "initial Monitor State flag (default 1)" :range (0 1))
  (:path "--input" *opt-input* "FILE" "console channel input bytes (default: none)")
  (:number "--dump" *opt-dump* "PA" "at the end: print 4 64-bit words from physical byte address PA in hex (default: none)" :range (0 262112)))

(defconstant +slice+      100000)
(defconstant +text-buf+   #x02100000)
(defconstant +text-room+  #x00F00000)

(define-state :packages (:sys.cy180 :sys.cy180.main))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *opt-no-gpu* 1
        *con-host-echo* 1)
  nil)

(define-machine-counters :frames *slices* :insns *insns* :clock *insns* :loaded ((apply-options)))

(defun machine-peek (address)
  "low 32 bits of physical word at ADDRESS"
  (declare (type u32 address))
  (if (<= (+ address 4) +ram-bytes+) (mem-read 32 address :be) 0))

(define-machine-files "cy180" (+text-buf+ +text-room+)
  :before ((apply-options)
           (cy180-power-on 1 (wrap 8 *opt-ring*) (wrap 16 *opt-seg*) *opt-start* (wrap 8 *opt-mon*)))
  :image (cy180-load-hex-bytes *opt-seg* *opt-start*)
  :streams (("--input" *opt-input* 1024 cy180-con-load-bytes))
  :loaded (*loaded* "bytes"))

(define-machine-frame cy180-run-sys nil nil *insn-limit* :slice (+slice+ *slices*)
  :ends ((:exit (= (cy180-exc *cpu*) +exc-halt+))
         (:fault (/= (cy180-exc *cpu*) +exc-none+)
                 "cy180: exception " (udec (cy180-exc *cpu*)) " at P " (hex (cy180-p *cpu*) 12)
                 " tpva " (hex (cy180-tpva *cpu*) 12))))

(define-machine-report "cy180"
  :line ("P " (hex (cy180-p *cpu*) 12) " MON " (dec (cy180-mon *cpu*))
         " X1 " (hex (aref (cy180-x *cpu*) 1) 16) " X2 " (hex (aref (cy180-x *cpu*) 2) 16)
         " A1 " (hex (aref (cy180-a *cpu*) 1) 12))
  :dump ((pa *opt-dump* 4 8) (<= (+ pa 8) +ram-bytes+) (hex (cy180-phys-read64 pa) 16)))

(define-machine-entry)
