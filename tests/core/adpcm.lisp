;;;; adpcm.lisp - tests of the ADPCM kinds (src/core/audio/adpcm.lisp): the derived steps, each clause by hand, long runs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The kinds here have the clauses that IMA's row has not. The sums of the long runs are those of decoders written by
;;;; hand, with their tables typed in, which the kinds took the place of.

(in-package :core)

(defadpcm wrapping (:steps (16 11 10 49)) (:moves -1 -1 -1 -1 2 5 7 9) (:delta :whole) (:wraps 12))
(defadpcm stepping (:step 127 24576) (:times 6 57 57 57 57 77 102 128 153) (:delta :whole) (:sample -32768 32767))

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (format t "FAIL ~A: got ~S, want ~S~%" label got want)))

(defmacro through (kind sample step &rest codes)
  "CODES through KIND from SAMPLE and STEP: ((sample step) ...)"
  `(let ((v ,sample) (i ,step) (seen nil))
     (dolist (c ',codes) (adpcm-decode ,kind c v i) (push (list v i) seen))
     (reverse seen)))

(defmacro long-run (kind step)
  "20000 codes of a generator: a sum over each sample and step"
  `(let ((v 0) (i ,step) (r 1) (h 0))
     (dotimes (n 20000)
       (setq r (logand (+ (* r 1103515245) 12345) #xFFFFFFFF))
       (adpcm-decode ,kind (logand (ash r -16) #xFF) v i)
       (setq h (logand (+ (* h 31) (logand v #xFFFF) i) #xFFFFFFFF)))
     h))

(check "steps: IMA has 89, the 9th, the 88th and the last"
       (list (length *adpcm-ima-steps*) (aref *adpcm-ima-steps* 8) (aref *adpcm-ima-steps* 87) (aref *adpcm-ima-steps* 88))
       '(89 16 29794 32767))
(check "steps: numbers and runs, a run's cap" (adpcm-steps '(1 2 (10 3 2 4) (100 2 1 4 500))) '(1 2 10 15 22 33 100 200 400 500))
;; step 7: 0 + 1 + 3 + 7 up; step 16: 2 + 4 + 8 + 16 down; step 34: 4 + 8 up; step 31: 3 down
(check "IMA: up, down, its parts rounded one by one" (through ima 0 0 7 15 1 8) '((11 8) (-19 16) (-7 15) (-10 14)))
(check "IMA: bits above the code's four say nothing" (through ima 0 0 #xF7 #x7F) '((11 8) (-19 16)))
(check "IMA: held at both ends, the index at the last step" (through ima 0 88 7 7 15 15) '((32767 88) (32767 88) (-28669 88) (-32767 88)))
(check "IMA: -32768 from outside stays on the way up" (through ima -32768 0 0) '((-32768 0)))
;; step 16: 15 * 16 / 8 = 30 up; index 9, step 37: 15 * 37 / 8 = 69 down
(check "whole and wrapping" (through wrapping 0 0 7 15 0) '((30 9) (-39 18) (-28 17)))
(check "wrapping: past 2047 comes -2048" (through wrapping 2047 0 0 8) '((-2047 0) (2047 0)))
;; step 127: 15 * 127 / 8 = 238, then 127 * 153 / 64 = 303; 303 * 3 / 8 = 113 down, then 303 * 57 / 64 = 269
(check "a step that is multiplied" (through stepping 0 127 7 9) '((238 303) (125 269)))
(check "a step held at both ends" (through stepping 0 24576 7 0) '((32767 24576) (32767 21888)))
(check "a step held below" (through stepping 0 127 0 8) '((15 127) (0 127)))
(check "20000 codes, IMA" (long-run ima 0) 3874344045)
(check "20000 codes, whole and wrapping" (long-run wrapping 0) 1095863136)
(check "20000 codes, a step that is multiplied" (long-run stepping 127) 2398746463)
