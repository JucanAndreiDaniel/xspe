;;;; maskdag.lisp - and-nots as masks in an expression that shares its lists
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

;;; the reference: the same rewrite by a walk that shares nothing
(defun mnd-plain (x &optional w)
  "X with each (logandc2 Y C), C a constant, inside a (wrap W ...) as the mask (logand Y M), M the bits below
   W that C leaves: the form a cover may find tiles for where the and-not has none. The low W bits pass
   through the bitwise operations and an IF's arms"
  (cond ((atom x) x)
        ((and (eq (car x) 'wrap) (integerp (second x)) (= (length x) 3))
         (list 'wrap (second x) (mnd-plain (third x) (second x))))
        ((and w (eq (car x) 'logandc2) (= (length x) 3) (integerp (third x)))
         (list 'logand (mnd-plain (second x) w) (logand (lognot (third x)) (1- (ash 1 w)))))
        ((and w (member (car x) '(logior logand logxor)))
         (cons (car x) (mapcar (lambda (y) (mnd-plain y w)) (cdr x))))
        ((and w (eq (car x) 'if) (= (length x) 4))
         (list 'if (mnd-plain (second x)) (mnd-plain (third x) w) (mnd-plain (fourth x) w)))
        (t (mapcar #'mnd-plain x))))

(defvar *mnd-seed* 1)
(defun mnd-next (m)
  (setf *mnd-seed* (logand (+ (* *mnd-seed* 1103515245) 12345) #x7FFFFFFF))
  (mod (ash *mnd-seed* -8) m))

(defun mnd-gen (d)
  (if (= d 0)
      (nth (mnd-next 4) '(a b 7 255))
      (let ((A) (B) (C))
        (case (mnd-next 9)
          (0 (let ((S (mnd-gen (- d 1)))) (list 'logxor S (list 'logand S 3))))
          (1 (progn (setf A (mnd-gen (- d 1))) (list 'wrap (nth (mnd-next 3) '(8 16 32)) A)))
          (2 (progn (setf A (mnd-gen (- d 1))) (list 'logandc2 A (mnd-next 256))))
          (3 (progn (setf A (mnd-gen (- d 1)) B (mnd-gen (- d 1))) (list 'logandc2 A B)))
          (4 (progn (setf A (mnd-gen (- d 1)) B (mnd-gen (- d 1)) C (mnd-gen (- d 1))) (list 'if A B C)))
          (5 (progn (setf A (mnd-gen (- d 1)) B (mnd-gen (- d 1))) (list '+ A B)))
          (6 (progn (setf A (mnd-gen (- d 1)) B (mnd-gen (- d 1))) (list 'logior A B)))
          (7 (progn (setf A (mnd-gen (- d 1)) B (mnd-gen (- d 1))) (list 'let (list (list 'v A)) B)))
          (8 (progn (setf A (mnd-gen (- d 1))) (list 'wrap 'n A)))))))

(let ((changed 0))
  (dotimes (i 400)
    (setf *mnd-seed* (+ i 1))
    (let ((x (list 'wrap 32 (mnd-gen 6))))
      (unless (equal (mask-and-not x) (mnd-plain x))
        (error "maskdag: expression ~D: got ~S, expected ~S" i (mask-and-not x) (mnd-plain x)))
      (unless (equal (mask-and-not x) x) (incf changed))))
  (when (< changed 100)
    (error "maskdag: only ~D expressions changed" changed)))

(let ((x (list 'logandc2 'a 5)))
  (dotimes (i 60)
    (setf x (list 'logxor x (list 'logand x 3))))
  (let ((r (third (mask-and-not (list 'wrap 32 x)))))
    (dotimes (i 60)
      (unless (eq (second r) (second (third r)))
        (error "maskdag: check 2 iteration ~D failed" i))
      (setf r (second r)))
    (unless (equal r (list 'logand 'a (logxor #xFFFFFFFF 5)))
      (error "maskdag: check 2 final result ~S" r))))

(let ((x '(+ (wrap 8 a) b)))
  (unless (eq (mask-and-not x) x)
    (error "maskdag: check 3 failed")))

(format t "PASS~%")
