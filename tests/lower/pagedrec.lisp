;;;; pagedrec.lisp - a DEFINE-PAGED function that calls itself keeps its whole value in the page's table
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;; PG-WIDE's first pass finds a return of 12 bits, and a later one, through PG-HIGH, a wider one. The table
;; of the scope was declared from the first, so a hit gave the low bits alone. tests/CMakeLists.txt:
;; lower_pagedrec (tests/golden/lower_pagedrec.out).
(in-package :core)

;; no type declared: its parameter is as wide as the argument found so far
(defun pg-high (x)
  (logior #x500000 x))

(defun pg-wide (d va)
  "VA's offset, under D calls with a frame above it"
  (declare (type (unsigned-byte 32) d) (type (unsigned-byte 64) va))
  (if (= d 0)
      (logand va #xFFF)
      (let ((x (pg-wide (- d 1) va)))
        (pg-high x))))
(define-paged pg-wide 1 12)

(defun pg-walk (d n)
  "N addresses of one page at depth D, in a loop that stores nothing: all but the first take the table"
  (declare (type (unsigned-byte 32) d n))
  (let ((s 0))
    (declare (type (unsigned-byte 64) s))
    (dotimes (i n)
      (setq s (logand (+ s (pg-wide d (+ #x7000 (* i 8)))) #xFFFFFFFFFFFF)))
    s))

(define-entry main "main" ()
  ;; the depth is read, so that one specialisation serves every level
  (mem-write 32 #x1000 2)
  (let ((d (mem-read 32 #x1000)))
    (declare (type (unsigned-byte 32) d))
    (host-write-string "walk ") (host-write-udec (pg-walk d 4)) (host-newline)
    (host-write-string "outside ") (host-write-udec (pg-wide d #x12345)) (host-newline))
  0)

#-ctil (main)
