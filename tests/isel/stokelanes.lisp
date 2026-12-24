;;;; stokelanes.lisp - STOKE's program runs over their tests: values, bad shifts, costs, searches.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A chain runs a program's instructions each over all the tests at once (stokecore.lisp, STKK-RUN).
;;;; Here are random programs and tests, many with a shift by the width or more on some tests only,
;;;; and random searches. For each test the program's value and badness, and for each program its
;;;; cost, distance, price and live slots, go into a digest; so does every search's answer. The
;;;; golden output is that of the run of one test at a time, which this one replaced, and the C ctil
;;;; lowered and the Lisp both give it.
(in-package :isel)
#-ctil (defun %natives (on) (declare (ignore on)) t)
(setq *print-pretty* nil)

(defvar *sl-seed* 1)
(defvar *sl-hash* 0)
(defvar *sl-bad* 0 "tests that had a bad shift")
(defvar *sl-part* 0 "programs bad on some of their tests and not on others")

(defun sl-rnd (n)
  (setq *sl-seed* (mod (+ (* *sl-seed* 6364136223846793005) 1442695040888963407) (ash 1 64)))
  (mod (ash *sl-seed* -17) n))
(defun sl-r64 () (logior (ash (sl-rnd (ash 1 32)) 32) (sl-rnd (ash 1 32))))
(defun sl-note (v)
  (setq *sl-hash* (mod (+ (* (logxor *sl-hash* v) #x100000001b3) 1) (ash 1 64))))

(defun sl-value (w)
  "an input: a small shift amount, one about the width, or any word"
  (case (sl-rnd 4) (0 (sl-rnd 8)) (1 (+ (max 0 (- w 2)) (sl-rnd 4))) (t (sl-r64))))

(defun sl-operand (i np)
  (let ((r (sl-rnd 10)))
    (cond ((and (< r 4) (> i 0)) (list 1 (sl-rnd i) 0))
          ((< r 8) (list 0 (sl-rnd np) 0))
          (t (list 2 0 (if (= (sl-rnd 2) 0) (sl-rnd 70) (sl-r64)))))))

(defun sl-program ()
  "a random start program on random tests: each test's value and badness, then the costs"
  (let* ((w (if (= (sl-rnd 2) 0) (nth (sl-rnd 4) '(8 16 32 64)) (1+ (sl-rnd 64))))
         (np (1+ (sl-rnd 4)))
         (len (1+ (sl-rnd 12)))
         (nt (if (= (sl-rnd 8) 0) 64 (1+ (sl-rnd 20))))
         (nbad 0))
    (stkc-begin w np len 0 1 0 1 1)
    (dotimes (i len)
      ;; a slot left out stays UNUSED; shifts (7 to 9) often
      (unless (= (sl-rnd 8) 0)
        (stkc-start-op i (if (= (sl-rnd 3) 0) (+ 7 (sl-rnd 3)) (1+ (sl-rnd 19))))
        (dotimes (q 3)
          (destructuring-bind (kind ix k) (sl-operand i np)
            (stkc-start-opnd i q kind ix k)))))
    (dotimes (tst nt)
      (dotimes (p np) (stkc-test-in tst p (sl-value w)))
      (stkc-test-out tst (sl-r64)))
    (stkc-prepare)
    (dotimes (tst nt)
      (sl-note (stkc-run-start tst))
      (let ((bad (stkc-cost-start 4)))
        (sl-note bad)
        (incf nbad bad)))
    (incf *sl-bad* nbad)
    (when (< 0 nbad nt) (incf *sl-part*))
    (dotimes (k 5) (sl-note (stkc-cost-start k)))))

(defun sl-search ()
  "a random search with shifts: its whole answer into the digest"
  (let* ((w (nth (sl-rnd 4) '(8 16 32 64)))
         (np (1+ (sl-rnd 3)))
         (tests (loop repeat (+ 1 (sl-rnd 24))
                      collect (let ((xs (loop repeat np collect (logand (sl-value w) (1- (ash 1 w))))))
                                (cons xs (logand (ash (first xs) (logand (car (last xs)) 7))
                                                 (1- (ash 1 w)))))))
         (ans (%stoke-search w np tests nil (1+ (sl-rnd 8)) (+ 100 (sl-rnd 300)) (1+ (sl-rnd 5))
                             nil (sl-r64) (sl-rnd 2) (sl-rnd 2) nil :cpu)))
    (labels ((walk (x)
               (cond ((consp x) (walk (car x)) (walk (cdr x)))
                     ((integerp x) (sl-note x))
                     ((symbolp x) (sl-note (length (symbol-name x))))
                     ((stringp x) (sl-note (length x))))))
      (walk ans))))

(defun sl-all (programs searches)
  (setq *sl-seed* 11 *sl-hash* 0 *sl-bad* 0 *sl-part* 0)
  (dotimes (i programs) (sl-program))
  (let ((h *sl-hash*))
    (setq *sl-hash* 0)
    (dotimes (i searches) (sl-search))
    (list h *sl-hash* *sl-bad* *sl-part*)))

(let ((c (progn (%natives t) (sl-all 600 60))))
  (format t "stokelanes: 600 programs ~16,'0X, ~D bad tests, ~D programs bad on a part of their tests~%"
          (first c) (third c) (fourth c))
  (format t "stokelanes: 60 searches ~16,'0X~%" (second c)))
(let ((c (progn (%natives t) (sl-all 40 4)))
      (l (progn (%natives nil) (prog1 (sl-all 40 4) (%natives t)))))
  (format t "stokelanes: 40 programs and 4 searches, the C and the Lisp ~:[differ~;agree~]~%" (equal c l)))
