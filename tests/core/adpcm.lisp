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

;;; ---- the kinds with a filter ------------------------------------------------------------------------

;; a filter of three, what the code leaves below a whole sample counts, and samples of more than 16 bits
(defadpcm fine (:filters 13 (0 0 0) (4096 8192 -8192)) (:range :down :fraction) (:sample -100000 100000))

(defmacro block-of (kind range filter history codes &optional (bits 4))
  "CODES through a block of KIND: the samples, then the places that it leaves"
  (let ((places (loop for nil in history collect (gensym "P"))))
    `(let (,@(mapcar #'list places history) (seen nil))
       (with-adpcm (,kind ,range ,filter) ,places
         (dolist (c ',codes) (push (adpcm-next c ,bits) seen)))
       (list (reverse seen) ,@places))))

(defmacro long-blocks (kind filter)
  "2000 blocks of 14 codes, each with a range and a filter of a generator's: a sum over the samples"
  `(let ((p 0) (q 0) (r 1) (h 0))
     (flet ((bits (n) (setq r (logand (+ (* r 1103515245) 12345) #xFFFFFFFF)) (ash r (- n 32))))
       (dotimes (n 2000)
         (with-adpcm (,kind (bits 4) ,filter) (p q)
           (dotimes (k 14) (adpcm-next (bits 8)) (setq h (logand (+ (* h 31) (logand p #xFFFF)) #xFFFFFFFF))))))
     h))

(check "SPU: the code at the top of 16 bits, 12 ranges down" (list (block-of spu 0 0 (0 0) (7 8)) (block-of spu 12 0 (0 0) (7 8)))
       '(((28672 -32768) -32768 28672) ((7 -8) -8 7)))
(check "SPU: ranges 13 to 15 are 9" (list (block-of spu 13 0 (0 0) (7)) (block-of spu 15 0 (0 0) (7))) '(((56) 56 0) ((56) 56 0)))
(check "SPU: bits above the code's and the range's say nothing" (block-of spu #x5C 0 (0 0) (#xF7)) '((7) 7 0))
;; 64 * 60 = 3840, + 32, / 64 = 60.5; -3840 + 32 = -3808, / 64 = -59.5
(check "SPU: filter 1, rounded" (list (block-of spu 12 1 (64 0) (0)) (block-of spu 12 1 (-64 0) (0))) '(((60) 60 64) ((-60) -60 -64)))
;; 100 * 115 - 50 * 52 = 8900, + 32, / 64 = 139; then 1 + (139 * 115 - 100 * 52 + 32) / 64 = 1 + 169
(check "SPU: filter 2, two samples back" (block-of spu 12 2 (100 50) (0 1)) '((139 170) 170 139))
(check "SPU: filters 5 to 7 are 4" (list (block-of spu 12 4 (1000 10) (0)) (block-of spu 12 7 (1000 10) (0)))
       '(((1897) 1897 1000) ((1897) 1897 1000)))
(check "SPU: held at both ends" (list (block-of spu 0 4 (32767 0) (7)) (block-of spu 0 4 (-32768 0) (8)))
       '(((32767) 32767 32767) ((-32768) -32768 -32768)))
;; -127 * 256 = -32512; 9 ranges down it is -63.5
(check "XA: codes of 8 bits, rounded down" (list (block-of spu 0 0 (0 0) (#x81) 8) (block-of spu 9 0 (0 0) (#x81) 8))
       '(((-32512) -32512 0) ((-64) -64 0)))
(check "DSP: the code times 2^range, and the block's weights" (block-of dsp 3 (2048 0) (100 7) (1 15)) '((108 100) 100 108))
;; 2^31 + 1024, / 2048: past 32 bits before it is divided
(check "DSP: weights and samples at their ends" (list (block-of dsp 0 (-32768 -32768) (-32768 -32768) (0))
                                                      (block-of dsp 15 (32767 32767) (-32768 -32768) (8)))
       '(((32767) 32767 -32768) ((-32768) -32768 -32768)))
;; the code 1 leaves 1/2 at 13 ranges down, and the last sample's half is the other
(check "a fraction counts in the sum" (list (block-of fine 13 1 (1 0 0) (1)) (block-of fine 13 0 (1 0 0) (1))) '(((1) 1 1 0) ((0) 0 1 0)))
(check "three samples back, past 16 bits, held" (block-of fine 0 1 (90000 30000 10000) (0 7)) '((65000 100000) 100000 65000 90000))
(check "28000 samples, SPU" (long-blocks spu (bits 3)) 632788894)
(check "28000 samples, DSP" (long-blocks dsp ((- (bits 16) 32768) (- (bits 16) 32768))) 2657194750)
