;;;; main.lisp - a machine of the CDC 1604 and 3000 series as a program: kit [options] IMAGE.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; IMAGE is an octal core image (loader.lisp). The typewriter types on the console; the paper tape's and the cards'
;;;; bytes are files. The run ends at a stop (exit status 0, the registers said), or as a fault at an instruction refused.
;;;; A "frame" is a slice of +SLICE+ instructions. No display: it runs as with --no-gpu.

(defpackage :sys.cdc48.main
  (:use :cl :core :lib :isa.cdc48 :sys.cdc48 :run))

(in-package :sys.cdc48.main)

(declaim (type u32 *opt-org* *opt-start* *opt-bank* *opt-keys* *opt-input* *opt-cards* *opt-dump*))
(defparameter *opt-org* 0)
(defparameter *opt-start* #xFFFFFFFF)
(defparameter *opt-bank* 0)
(defparameter *opt-keys* 1)
(defparameter *opt-input* arg-none)
(defparameter *opt-cards* arg-none)
(defparameter *opt-dump* #xFFFFFFFF)

;; the options that the machine's core and equipment take
(defmacro define-cdc48-machine-options ()
  (let ((bits (- (integer-length +mwords+) 1)) (banks (feature-p :banked :paged)))
    `(define-machine-options
         ,(format nil "IMAGE: a CDC ~A core image, octal ~D-bit words (~:[~;\"@OOOOOO\" sets ~:*~D-bit origin, ~]\"*\" comments)"
                  (subseq (machine-name) 3) +word-bits+ (when (= +origins+ 1) bits))
       (:number "--org" *opt-org* "ADDR" ,(format nil "~D-bit word address of IMAGE's first word in decimal (default 0)" bits)
                :range (0 ,(- +mwords+ 1)))
       (:number "--start" *opt-start* "ADDR"
                ,(format nil "15-bit word address~:[~; in --bank~] where execution starts (default: low 15 bits of --org)" banks)
                :range (0 32767))
       ,@(when banks
           '((:number "--bank" *opt-bank* "N" "initial Instruction/Operand bank 0..7 (default 0)" :range (0 7))))
       (:number "--keys" *opt-keys* "N" "console switches: bits 0-2 jump keys 1-3, bits 3-5 stop keys 1-3 (default 1)"
                :range (0 63))
       (:path "--input" *opt-input* "FILE" "paper tape reader input bytes (default: none)")
       ,@(when (machine-fact :cards)
           '((:path "--cards" *opt-cards* "FILE" "card reader input deck bytes (default: none)")))
       (:number "--dump" *opt-dump* "ADDR"
                ,(format nil "at the end: print 8 ~D-bit words from ~D-bit ADDR in octal (default: none)" +word-bits+ bits)
                :range (0 ,(- +mwords+ 1))))))
(define-cdc48-machine-options)

(defconstant +slice+ 100000)
(defconstant +text-buf+ #x01000000)       ; a file's bytes, above core
(defconstant +text-room+ #x00F00000)

(define-state :packages (:sys.cdc48 :sys.cdc48.main) :variables (*state-version*))
(define-state-version 1)          ; 0: the states of the three machines when each had its own package

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *opt-no-gpu* 1
        *tty-host-echo* 1)
  nil)

;; the virtual clock: the nominal instruction's microseconds
(define-machine-counters :frames *slices* :insns *insns*
                         :clock (macrolet ((usec () (machine-fact :usec))) (* *insns* (usec)))
                         :loaded ((apply-options)))

(defun machine-peek (address)
  "low 32 bits of the word at core address ADDRESS"
  (declare (type u32 address))
  (if (< address +mwords+) (wrap 32 (core-word address)) 0))

;; P is a word's address: with 48-bit words the processor counts their halves
(defmacro p-word () (if (= +word-bits+ 48) '(ash (cdc48-pc *cpu*) -1) '(cdc48-pc *cpu*)))

;; what the machine reads, how it ends and what it says of itself, under its own name
(defmacro define-cdc48-machine-frame ()
  (let ((name (machine-name)))
    `(progn
       (define-machine-files ,name (+text-buf+ +text-room+)
         :before ((apply-options) (clear-core))
         :image (load-octal-bytes *opt-org*)
         :streams (("--input" *opt-input* ,+buffer+ pt-load-bytes)
                   ,@(when (machine-fact :cards) `(("--cards" *opt-cards* ,+buffer+ card-load-bytes))))
         :loaded (*loaded* "words")
         :after ((power-on 0 (if (= *opt-start* #xFFFFFFFF) (logand *opt-org* #x7FFF) *opt-start*)
                           (wrap 8 *opt-keys*) (wrap 8 *opt-bank*))))
       (define-machine-frame cpu-run nil nil *insn-limit* :slice (+slice+ *slices*)
         :ends ((:fault (/= (cdc48-exc *cpu*) 0)
                        ,(format nil "~A: instruction refused at P " name) (hex (p-word) 4)
                        " (refusal " (udec (cdc48-refused *cpu*)) ")")
                (:exit (/= (cdc48-stop *cpu*) +stop-run+))))
       (define-machine-report ,name
         :line (,@(when (feature-p :paged) '("RELOC " (oct (cdc48-reloc *cpu*) 1) " "))
                ,@(when (feature-p :banked :paged)
                    '("IB " (oct (cdc48-ib *cpu*) 1) " OB " (oct (cdc48-ob *cpu*) 1) " "))
                "P " (oct (p-word) 5)
                " A " (oct (aref (isa.cdc48::cdc48-r *cpu*) 0) +octal-digits+)
                " Q " (oct (aref (isa.cdc48::cdc48-r *cpu*) 1) +octal-digits+)
                ,@(loop for b from 1 to (machine-fact :shown-b)
                        append `(,(format nil " B~D " b) (oct (aref (cdc48-b *cpu*) ,b) 5))))
         :dump ((a *opt-dump* 8 1) (< a +mwords+) (oct (core-word a) +octal-digits+))))))
(define-cdc48-machine-frame)

(define-machine-entry)
