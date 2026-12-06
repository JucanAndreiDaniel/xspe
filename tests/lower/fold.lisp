;;;; fold.lisp - a comparison whose answer its own types already settle, lowered
;; A comparison between a value and a constant whose answer the value's type's own range
;; decides (for example an unsigned value against 0) folds to a constant, which keeps the
;; generated C free of the comparisons that a compiler sees as always true or false and
;; -Werror makes an error. The same relation with the constant on the left answers the
;; other way, so that one is not folded. The values here are read from a global, so only a
;; type settles a comparison and no literal can. tests/CMakeLists.txt: lower_fold (the
;; values) and lower_fold_c (the C it emits).

(in-package :core)

(declaim (type (simple-array (unsigned-byte 8) (4)) *fold-u*))
(defparameter *fold-u* (make-array 4 :element-type '(unsigned-byte 8)
                                 :initial-contents '(3 200 0 255)))

(declaim (type (simple-array (signed-byte 8) (4)) *fold-s*))
(defparameter *fold-s* (make-array 4 :element-type '(signed-byte 8)
                                 :initial-contents '(-5 -1 0 127)))

(defun show (what v)
  (declare (type (unsigned-byte 64) v))
  (host-write-string what)
  (host-write-string " = ")
  (host-write-dec v)
  (host-newline))

(defun folded (ea k)
  "the comparisons an unsigned or a signed byte's own range settles"
  (declare (type (unsigned-byte 8) ea) (type (signed-byte 8) k))
  (show "lt ea 0 (always false)" (if (< ea 0) 1 0))
  (show "ge ea 0 (always true)" (if (>= ea 0) 1 0))
  (show "gt ea 255 (always false)" (if (> ea 255) 1 0))
  (show "le ea 255 (always true)" (if (<= ea 255) 1 0))
  (show "lt ea 256 (always true)" (if (< ea 256) 1 0))
  (show "lt k -128 (always false)" (if (< k -128) 1 0))
  (show "ge k -128 (always true)" (if (>= k -128) 1 0))
  (show "gt k 127 (always false)" (if (> k 127) 1 0))
  (show "le k 127 (always true)" (if (<= k 127) 1 0))
  (show "and lt-ea-0 gt-ea-255 (a settled false ends it)" (if (and (< ea 0) (> ea 255)) 1 0))
  (show "and ge-ea-0 gt-ea-0 (a settled true adds nothing)"
        (if (and (>= ea 0) (> ea 0)) 1 0))
  nil)

(defun not-folded (ea k)
  "the same relations, where only the value's own answer lands"
  (declare (type (unsigned-byte 8) ea) (type (signed-byte 8) k))
  (show "lt ea 2" (if (< ea 2) 1 0))
  (show "ge k 0" (if (>= k 0) 1 0))
  (show "lt 0 ea (the constant on the left)" (if (< 0 ea) 1 0))
  (show "lt 16 ea (the constant on the left)" (if (< 16 ea) 1 0))
  (show "lt 1 ea (the constant on the left)" (if (< 1 ea) 1 0))
  (show "lt 0 k (the constant on the left)" (if (< 0 k) 1 0))
  (show "and lt-ea-2 lt-ea-0" (if (and (< ea 2) (< ea 0)) 1 0))
  (show "and ge-k-0 lt-0-k" (if (and (>= k 0) (< 0 k)) 1 0))
  nil)

(define-entry main "main" ()
  (folded (aref *fold-u* 1) (aref *fold-s* 0))
  (not-folded (aref *fold-u* 0) (aref *fold-s* 0))
  nil)
