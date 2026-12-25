;;;; main.lisp - Varvara as a program: a ROM loaded, its vectors run a frame at a time, its screen shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The machine of XSPE_MACHINE=varvara: kit [options] ROM [-- ARGS...].
;;;; ROM is a Uxn ROM (uxnasm's output: the bytes from #0100). ARGS reach
;;;; the console's vector as arguments. --input FILE gives the console its
;;;; standard input (the platform reads files by offset, which a pipe does
;;;; not take). The output goes to standard output, Console/error to
;;;; standard error. The exit status is System/state's low 7 bits.
;;;; A frame is 1/60 s of the virtual clock (loop.lisp).

(defpackage :sys.varvara.main
  (:use :cl :core :lib :isa.uxn :sys.varvara :run))

(in-package :sys.varvara.main)

(declaim (type u32 *opt-more* *opt-input*) (type u64 *opt-hash* *opt-no-end*))
(defparameter *opt-more* arg-none)
(defparameter *opt-input* arg-none)
(defparameter *opt-hash* 0)
(defparameter *opt-no-end* 0)

(define-machine-options "ROM: a Uxn ROM (the bytes from #0100)"
  (:path "--input" *opt-input* "FILE" "the console's input: FILE's bytes, then its end (default: the end at once)")
  (:flag "--no-input-end" *opt-no-end* "no end event (type 4) after the input: a program that waits keeps waiting")
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the screen every N frames (default 0: never)")
  (:rest "--" *opt-more* "ARGS" "the console's arguments"))

(defconstant +stage-room+ #xF000)

(define-state :packages (:sys.varvara))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3) *hash-every* *opt-hash* *deterministic* (wrap 8 *opt-deterministic*)
        *no-input-end* (wrap 8 *opt-no-end*))
  nil)

(defun machine-size () (vv-size))
(defun machine-open ()
  (setq sys.varvara::*vv-told-size* 0)
  (sys.varvara::vv-video-mode)
  0)
(define-machine-counters :frames *frames* :insns *insns* :clock (vv-clock-usec)
                         :loaded ((apply-options) (setq sys.varvara::*vv-told-size* 0)))
(defun machine-peek (address) (declare (type u32 address)) (uxn-ram8 (logand address #xfffff)))

(defun open-arg (i)
  "host argument I as a file -> its handle, or a negative number"
  (declare (type u32 i))
  (let ((n (host-arg i #x00110000 +stage-room+)))
    (if (or (<= n 0) (>= n +stage-room+))
        -1
        (host-file-open #x00110000 (wrap 32 n)))))

(defun machine-boot ()
  (apply-options)
  (vv-power-on)
  (let ((h (open-arg *opt-image*)))
    (cond
      ((< h 0) (say 0 "varvara: the ROM does not open") fmt-e-io)
      ((< (vv-load-rom h) 0)
       (host-file-close (wrap 32 h))
       (say 0 "varvara: the ROM does not fit the 16 banks of 64 KiB from #0100")
       fmt-e-space)
      (t
       (say 1 "varvara: ROM of " (udec (host-file-size (wrap 32 h))) " bytes")
       (host-file-close (wrap 32 h))
       (if (= *opt-input* arg-none)
           (setq *in-handle* -1 *in-at* 0 *in-size* 0)
           (let ((ih (open-arg *opt-input*)))
             (if (< ih 0)
                 (setq *in-handle* -2)
                 (setq *in-handle* ih *in-at* 0 *in-size* (wrap 64 (host-file-size (wrap 32 ih)))))))
       (if (= *in-handle* -2)
           (progn (say 0 "varvara: --input does not open") fmt-e-io)
           (progn
             (setq *arg-first* (if (= *opt-more* arg-none) 0 *opt-more*))
             (vv-boot (if (and (/= *opt-more* arg-none) (> (host-arg *opt-more* #x00110000 +stage-room+) 0)) 1 0))
             fmt-ok))))))

(defun machine-run (until)
  (declare (type u64 until) (ignore until))
  (cond ((= *halted* 1) +run-exit+)
        ;; a program that drew and set no vector ends after the frame that shows it
        ((and (vv-idle-p) (> *frames* 0)) +run-exit+)
        (t (vv-frame)
           (if (or (= *halted* 1) (vv-idle-p)) +run-exit+ +run-go+))))

(defun machine-exit-status () (vv-exit-code))

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*) " pc " (hex (uxn-pc *cpu*) 4)
       " wsp " (hex (uxn-wsp *cpu*) 2) " rsp " (hex (uxn-rsp *cpu*) 2))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (say 1 "run: instructions " (udec *insns*) ", vectors " (udec *vectors*) ", frames " (udec *frames*))
  (when (/= *audio-notes* 0)
    (say 0 "run: " (udec *audio-notes*) " audio notes not played (the Audio devices are not described yet)"))
  ;; the times go to standard output, the program's: only when asked, and never with --deterministic
  (when (and (= *deterministic* 0) (>= *fmt-verbose* 1))
    (say-run-times (vv-clock-usec) real-us *frames* *insns*))
  nil)

(define-machine-entry)
