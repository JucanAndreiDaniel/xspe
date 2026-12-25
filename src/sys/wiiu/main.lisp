;;;; main.lisp - Wii U as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.wiiu.main
  (:use :cl :core :lib :isa.ppc :os.cafe :sys.wiiu :run))

(in-package :sys.wiiu.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a Cafe OS RPX/RPL (.rpx/.rpl) or big-endian 32-bit PowerPC ELF (.elf)"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the TV picture every N frames (default 0: never)"))

(define-state :packages (:sys.wiiu :os.cafe))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  (wiiu-select-core *core-id*)
  nil)

(defun virtual-usec () (wiiu-clock-usec))
(defun machine-size () (wiiu-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (wiiu-peek32 address))

(defun machine-boot ()
  (apply-options)
  (wiiu-reset)
  (let ((r (wiiu-load-file *opt-image*)))
    (when (= r 0) (wiiu-boot))
    r))

(defun machine-open ()
  (present:present-video-mode *tv-fb-w* *tv-fb-h* 16 9)
  0)

(defun machine-run (until)
  (declare (type u64 until) (ignore until))
  (setq *frame-limit* (wrap 64 (+ *frames* 1)) *insn-limit* *opt-insns* *wiiu-stop* 0)
  (wiiu-run)
  (cond ((= *wiiu-stop* 2) +run-exit+)
        ((= *wiiu-stop* 3) +run-fault+)
        (t +run-go+)))

(defun machine-exit-status ()
  (wrap 32 *exit-code*))

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " core " (udec *core-id*) " pc " (hex (wrap 32 (ppu-pc (cur-cpu))) 8)
       " cafe " (udec *cafe-calls*))
  nil)

(defmacro wiiu-rec-summary ()
  (when (and (find-package :rec) (find-symbol "REC-SUMMARY" :rec))
    `(when (= *opt-interp* 0) (,(find-symbol "REC-SUMMARY" :rec)))))

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*)
         ", cafe " (udec *cafe-calls*) ", exit " (udec *exit-code*)
         ", pc " (hex (wrap 32 (ppu-pc (cur-cpu))) 8))
    (say-run-times virtual real-us *frames* *insns*)
    (rec-say-summary)
    (wiiu-rec-summary))
  nil)

(define-machine-entry)
