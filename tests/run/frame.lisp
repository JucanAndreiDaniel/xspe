;;;; frame.lisp - a machine without a picture declares its frame, files and report (src/run/machine.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; A machine of the test's own: "instructions" are counted, its processor ends when the test says.

(in-package :run)

(declaim (type u32 *opt-tape* *opt-deck* *opt-words*) (type u64 *slices* *insns* *limit*) (type u8 *halt* *exc*))
(defparameter *opt-tape* arg-none)
(defparameter *opt-deck* arg-none)
(defparameter *opt-words* #xFFFFFFFF)
(defparameter *slices* 0)
(defparameter *insns* 0)
(defparameter *limit* 0)
(defparameter *halt* 0)
(defparameter *exc* 0)
(defparameter *status* 0)               ; what the image's loader answers
(defparameter *called* nil)              ; what was called, in order
(defun note (&rest what) (push what *called*) 0)
(defun bytes-at (ea n) (loop for i below n collect (mem-read 8 (+ ea i))))

(define-machine-counters :frames *slices* :insns *insns*)
(defun run-some (n) (declare (type u32 n)) (note 'run n *limit*) (setq *insns* (+ *insns* n)) n)
(defun load-image (ea size org) (declare (type u32 ea size org)) (note 'image (bytes-at ea size) org) *status*)
(defun load-tape (ea size) (declare (type u32 ea size)) (note 'tape (bytes-at ea size)) 7)
(defun load-deck (ea size) (declare (type u32 ea size)) (note 'deck (bytes-at ea size)) nil)

(define-machine-files "toy" (#x01000000 8)
  :before ((note 'before))
  :image (load-image 5)
  :streams (("--tape" *opt-tape* 4 load-tape) ("--deck" *opt-deck* 2 load-deck))
  :loaded (*insns* "words")
  :after ((note 'after)))
(define-machine-frame run-some nil nil *limit* :slice (100 *slices*)
  :ends ((:exit (= *halt* 1))
         (:fault (/= *exc* 0) "toy: exception " (udec *exc*) " at " (hex *insns* 4))
         (:exit (= *halt* 2))))
(define-machine-report "toy"
  :line ("N " (oct *insns* 4) " " (dec *halt*))
  :dump ((a *opt-words* 4 2) (< a 100) (oct (* a a) 6)))

(defun file (name n) (lib::ref-host-file-put name (coerce (loop for i below n collect (+ i 65)) 'vector)))
(loop for (name n) in '(("empty" 0) ("two" 2) ("three" 3) ("four" 4) ("five" 5) ("eight" 8) ("nine" 9)) do (file name n))
(defun boot (status image &optional tape deck)
  "a boot with the files named, NIL for an option not given"
  (setq lib::*ref-host-args* (list image (or tape "") (or deck "")) *opt-image* 0 *opt-tape* (if tape 1 arg-none)
        *opt-deck* (if deck 2 arg-none) *status* status *called* nil)
  (stage-reset)
  (let ((r (machine-boot)))
    (format t "boot ~S ~S ~S: ~D ~S, open ~D~%" image tape deck r (reverse *called*)
            (count-if #'identity lib::*ref-host-handles*))))

(boot 0 "eight")
(boot 0 "empty" "four" "two")
(boot 0 "two" "empty")
(boot 0 "nine" "four")                  ; larger than its room
(boot 0 "gone" "four")
(boot fmt-e-space "two" "four")       ; the loader's own answer, no file after it
(boot 0 "two" "five" "two")
(boot 0 "two" "gone" "two")
(boot 0 "two" nil "three")
(boot 0 "")

(defun run-once (halt exc insns)
  (setq *halt* halt *exc* exc *opt-insns* insns *called* nil)
  (let ((r (machine-run 0)))
    (format t "run ~D ~D: ~A ~S slices ~D~%" halt exc
            (cond ((= r +run-go+) "go") ((= r +run-exit+) "exit") ((= r +run-fault+) "fault")) (reverse *called*) *slices*)))
(run-once 0 0 0)
(run-once 0 0 50)
(run-once 0 9 0)
(run-once 1 9 0)                        ; the first end that holds
(run-once 2 9 0)
(run-once 2 0 0)

(machine-status)
(machine-summary 0)
(setq *opt-words* 95)                   ; 95, 97, 99; 101 is past the end
(machine-summary 0)
(setq *opt-words* 0)
(machine-summary 0)
(setq *fmt-verbose* 0)                  ; the registers and the words are said even so
(machine-summary 0)
(write-oct #o1777777777777777777777 22)
(write-oct 8 1)
(write-oct 8 0)
(host-newline)
