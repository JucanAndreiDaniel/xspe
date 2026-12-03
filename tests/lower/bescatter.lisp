;; lowering: a loop storing the low N bytes of a value big-endian into a byte array, wrapping at its end (an SPU
;; local store's store), becomes one store where it does not wrap (be_scatter_rewrite, lower.c); against the same
;; store written so that it is not matched, for every start (some past the array's end) and every N from 0 to 16,
;; of a 128-bit and a 32-bit value
(in-package :core)
(declaim (type (simple-array (unsigned-byte 8) (64)) *scatter-a* *scatter-b*))
(defvar *scatter-a* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *scatter-b* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))

(defun scatter (base n v)
  "matched: the low N bytes of V from BASE, wrapping at 64"
  (declare (type (unsigned-byte 32) base) (type (unsigned-byte 5) n) (type (unsigned-byte 128) v))
  (dotimes (i n)
    (setf (aref *scatter-a* (logand (+ base i) 63)) (ldb (byte 8 (* 8 (- n 1 i))) v)))
  nil)

(defun scatter-ref (base n v)
  "not matched (the shift written another way): the same bytes"
  (declare (type (unsigned-byte 32) base) (type (unsigned-byte 5) n) (type (unsigned-byte 128) v))
  (dotimes (i n)
    (setf (aref *scatter-b* (logand (+ base i) 63)) (ldb (byte 8 (- (* 8 n) (* 8 (+ i 1)))) v)))
  nil)

(defun scatter32 (base n v)
  "matched, from a 32-bit value: the bytes past its 4th are 0"
  (declare (type (unsigned-byte 32) base v) (type (unsigned-byte 5) n))
  (dotimes (i n)
    (setf (aref *scatter-a* (logand (+ i base) 63)) (ldb (byte 8 (* (- n 1 i) 8)) v)))
  nil)

(defun scatter32-ref (base n v)
  (declare (type (unsigned-byte 32) base v) (type (unsigned-byte 5) n))
  (dotimes (i n)
    (setf (aref *scatter-b* (logand (+ i base) 63)) (ldb (byte 8 (- (* 8 n) (* 8 (+ i 1)))) v)))
  nil)

(defun fill-both ()
  (dotimes (i 64)
    (setf (aref *scatter-a* i) (wrap 8 (+ (* 37 i) 11)) (aref *scatter-b* i) (wrap 8 (+ (* 37 i) 11)))))

(defun same-p ()
  (let ((r 1))
    (declare (type (unsigned-byte 1) r))
    (dotimes (i 64) (unless (= (aref *scatter-a* i) (aref *scatter-b* i)) (setq r 0)))
    r))

(define-entry main "main" ()
  (let ((ok 0) (bad 0) (v #x0123456789ABCDEFFEDCBA9876543210))
    (declare (type (unsigned-byte 32) ok bad) (type (unsigned-byte 128) v))
    (dotimes (base 80)
      (dotimes (n 17)
        (fill-both) (scatter base n v) (scatter-ref base n v)
        (let ((a (same-p)))
          (fill-both) (scatter32 base n #xA1B2C3D4) (scatter32-ref base n #xA1B2C3D4)
          (if (and (= a 1) (= (same-p) 1)) (setq ok (+ ok 1)) (setq bad (+ bad 1))))))
    (host-write-string "stores equal ") (host-write-udec ok) (host-write-string ", different ")
    (host-write-udec bad) (host-newline)
    (fill-both) (scatter 56 16 v)
    (host-write-string "16 from 56: ")
    (dotimes (i 8) (host-write-hex (aref *scatter-a* (+ 56 i)) 2))
    (host-write-string " / ")
    (dotimes (i 8) (host-write-hex (aref *scatter-a* i) 2))
    (host-newline))
  nil)
