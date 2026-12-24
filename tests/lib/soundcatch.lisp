;;;; soundcatch.lisp - a host that keeps the sound blocks it is given, and what was wanted of them compared.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For the tests of a machine's sound output (tests/sys/*/sndout.lisp): after the machine's files, before the test's.
;;;; The host's two audio functions of lib are this file's, evaluated only.

(in-package :lib)

(defvar *got* nil)                      ; the frames given, the last first: (left's bits . right's)
(defvar *got-periods* nil)              ; the periods' numbers, the last first
(setf (symbol-function 'host-audio-block)
      (lambda (port ea channels volume)
        (declare (ignore port channels volume))
        (dotimes (i 256) (push (cons (mem-read 32 (+ ea (* 8 i))) (mem-read 32 (+ ea (* 8 i) 4))) *got*))
        0)
      (symbol-function 'host-audio-period) (lambda (k) (push k *got-periods*) 0))

(defun sound-caught (name count full want)
  "NAME's blocks compared with the first COUNT frames' whole blocks of (funcall WANT K): the two levels of frame K,
   FULL being the level of 1.0. Said, and the caught ones dropped"
  (let ((frames (reverse *got*)) (bad 0) (first -1) (k 0))
    (dolist (f frames)
      (multiple-value-bind (l r) (funcall want k)
        (unless (and (= (car f) (f32-bits (/ (float l 1.0) full))) (= (cdr f) (f32-bits (/ (float r 1.0) full))))
          (when (= bad 0) (setq first k))
          (setq bad (+ bad 1))))
      (setq k (+ k 1)))
    (format t "~A: ~D frames of ~D whole blocks, periods~{ ~D~}, wrong ~D~@[, the first ~D~]~%"
            name (length frames) (floor count 256) (reverse *got-periods*) bad (and (> bad 0) first))
    (setq *got* nil *got-periods* nil))
  nil)
;;; For a machine's sound test through its bus (tests/sys/{c64,st}/dev.lisp), after the kit's main.lisp: a tone's periods
;;; in the frames, and a save and a load of what its DEFINE-STATE holds

(defun sound-rises (frames low-p)
  "the frames at which FRAMES (the bits of one side) stop being LOW-P"
  (loop for (a b) on frames for k from 1
        when (and b (funcall low-p a) (not (funcall low-p b))) collect k))

(defun sound-state-save (globals)
  "those of GLOBALS that the machine's DEFINE-STATE holds, by their package or by name, each with a copy of its value"
  (loop for s in globals
        when (or (member s core::*ctil-state*)
                 (member (package-name (symbol-package s)) core::*ctil-state* :test #'equal))
          collect (cons s (let ((v (symbol-value s))) (if (arrayp v) (copy-seq v) v)))))

(defun sound-state-load (saved)
  (dolist (s saved) (setf (symbol-value (car s)) (cdr s))))
