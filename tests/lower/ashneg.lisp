;; lowering: ASH of negative integers by a count known only at run time
;; (checked left shifts undone by an arithmetic shift, so a negative value
;; is not taken for an overflow), at the 63/64/127 boundaries; printed by
;; the lowered program and by ctil --eval alike (tests/golden/lower_ashneg.out)
(in-package :core)
(declaim (type (signed-byte 64) *x* *n*))
(defvar *x* 0)
(defvar *n* 0)
(declaim (type (signed-byte 128) *w*))
(defvar *w* 0)

(defun show (r)
  "R (an exact integer of at most 128 bits) as its high and low 64-bit halves"
  (declare (type (signed-byte 128) r))
  (host-write-dec (sext 64 (wrap 64 (ash r -64))))
  (host-write-string " ")
  (host-write-hex (wrap 64 r) 16)
  (host-newline))

(defun shl (x n)
  (declare (type (signed-byte 64) x n))
  (the (signed-byte 128) (ash x n)))

(defun shl-wide (w n)
  (declare (type (signed-byte 128) w) (type (signed-byte 64) n))
  (the (signed-byte 128) (ash w n)))

(defun shl-wide-10 (w)
  (declare (type (signed-byte 128) w))
  (the (signed-byte 128) (ash w 10)))

(define-entry main "main" ()
  (setq *x* -5 *n* 3) (show (shl *x* *n*))
  (setq *x* -1 *n* 63) (show (shl *x* *n*))
  (setq *x* -1 *n* 64) (show (shl *x* *n*))
  (setq *x* -1 *n* 127) (show (shl *x* *n*))
  (setq *x* 1 *n* 126) (show (shl *x* *n*))
  (setq *x* -5 *n* -1) (show (shl *x* *n*))
  (setq *x* 0 *n* 500) (show (shl *x* *n*))
  (setq *w* -5 *n* 100) (show (shl-wide *w* *n*))
  (setq *w* -5) (show (shl-wide-10 *w*))
  nil)
#-ctil (main)
