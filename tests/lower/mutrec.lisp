;;;; mutrec.lisp - functions that call one another keep their values
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;; A function of a cycle of calls was lowered with what was known of the others' returns at the time, and not
;; again when that changed: it could keep a narrow return and truncate the value (MR-R0), lose a boolean one,
;; or be refused for a type that ctil had made up (MR-UNC) or had recorded as none (MR-SELF).
;; tests/CMakeLists.txt: lower_mutrec (tests/golden/lower_mutrec.out).
(in-package :core)

;; two booleans: MR-ODD's first pass knows only its NIL branch
(defun mr-even (n)
  (declare (type (unsigned-byte 32) n))
  (if (= n 0) t (mr-odd (- n 1))))

(defun mr-odd (n)
  (declare (type (unsigned-byte 32) n))
  (if (= n 0) nil (mr-even (- n 1))))

;; three, through AND and OR, each with two calls
(defun mr-a (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-a nil))
  (or (and (= n 1) (mr-b n (- d 1))) (mr-c n (- d 1))))

(defun mr-b (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-b nil))
  (and (mr-a n (- d 1)) (mr-c (+ n 1) (- d 1))))

(defun mr-c (n d)
  (declare (type (unsigned-byte 32) n d))
  (cond ((= d 0) (> n 1))
        ((mr-b (+ n 1) (- d 1)) t)
        (t (mr-a (+ n 1) (- d 1)))))

;; integers: MR-NARROW takes a return of MR-WIDE before the last branch of MR-WIDE has widened it
(defun mr-wide (n)
  (declare (type (unsigned-byte 32) n))
  (if (= n 0)
      1
      (let ((x (mr-narrow (- n 1))))
        (if (> n 3) 100000 x))))

(defun mr-narrow (n)
  (declare (type (unsigned-byte 32) n))
  (if (= n 0)
      2
      (let ((y (mr-wide (- n 1))))
        y)))

;; a callee that is not in the cycle until a return of it is known
(defun mr-pick (x y)
  (if x (mr-ring (- y 1)) nil))

(defun mr-ring (n)
  (declare (type (unsigned-byte 32) n))
  (if (= n 0) t (mr-pick (mr-even n) n)))

;; a ring of three: MR-R0 was finished with the narrow return found first, and gave 44 for 300
(defun mr-r0 (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-r0 0))
  (mr-r1 (+ n 2) (- d 1)))

(defun mr-r1 (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-r1 1))
  (let ((y (mr-r2 (+ n 3) (- d 1)))) y))

(defun mr-r2 (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-r2 200))
  (if (< n 6) (mr-r0 (+ n 1) (- d 1)) 300))

;; the checker of patterns' shape: a LET of a return not found yet was given an integer type, which the
;; booleans around it then refused
(defun mr-unc (rows cols)
  (declare (type (unsigned-byte 32) rows cols))
  (when (= cols 0) (return-from mr-unc (= rows 0)))
  (let ((result nil))
    (cond ((= (logand rows 3) 0) (setq result nil))
          ((= (logand rows 3) 1)
           (setq result (mr-dmat rows cols))
           (dotimes (c 2) (unless result (setq result (mr-spz rows cols c)))))
          ((= (logand rows 3) 2)
           (setq result (mr-spl rows cols))
           (dotimes (i 2) (when (not result) (setq result (mr-spl (+ rows i) cols)))))
          (t (setq result (mr-dmat rows cols))))
    result))

(defun mr-dmat (rows cols)
  (declare (type (unsigned-byte 32) rows cols))
  (let ((r (mr-unc (ash rows -1) (- cols 1)))) r))

(defun mr-spl (rows cols)
  (declare (type (unsigned-byte 32) rows cols))
  (when (= rows 7) (return-from mr-spl nil))
  (let ((r (mr-unc (ash rows -2) (- cols 1)))) r))

(defun mr-spz (rows cols c)
  (declare (type (unsigned-byte 32) rows cols c))
  (let ((r (mr-unc (+ (ash rows -2) c) (- cols 1)))) r))

;; a RETURN-FROM of a return not found yet recorded that the block gives no value
(defun mr-self (n d)
  (declare (type (unsigned-byte 32) n d))
  (when (= d 0) (return-from mr-self t))
  (when (> n 5) (return-from mr-self (let ((x (mr-self (+ n 2) (- d 1)))) x)))
  (< n 3))

(defun mr-row (i one)
  (declare (type (unsigned-byte 32) i one))
  (host-write-dec i) (host-write-string ": ")
  (host-write-dec (if (mr-even i) 1 0))
  (host-write-dec (if (mr-odd i) 1 0))
  (host-write-dec (if (mr-a one i) 1 0))
  (host-write-dec (if (mr-b one i) 1 0))
  (host-write-dec (if (mr-c one i) 1 0))
  (host-write-dec (if (mr-ring i) 1 0))
  (host-write-string " ")
  (host-write-dec (mr-wide i)) (host-write-string " ")
  (host-write-dec (mr-narrow i)) (host-write-string " ")
  (host-write-dec (mr-r0 i 4)) (host-write-string " ")
  (host-write-dec (mr-r2 i 4)) (host-write-string " ")
  (host-write-dec (if (mr-unc i 4) 1 0))
  (host-write-dec (if (mr-self i 4) 1 0))
  (host-newline))

(define-entry main "main" ()
  (mem-write 32 #x1000 8) (mem-write 32 #x1004 1)
  (let ((n (mem-read 32 #x1000))
        (one (mem-read 32 #x1004)))
    (declare (type (unsigned-byte 32) n one))
    (dotimes (i n)
      (mr-row i one))))

#-ctil (main)
