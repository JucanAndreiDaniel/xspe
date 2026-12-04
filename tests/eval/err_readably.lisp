;; SPDX-License-Identifier: GPL-3.0-or-later
;; *print-readably*: an object that reads back prints as it does without it;
;; an object that does not read back is an error (without it a hash table
;; prints nothing, and a struct prints a form that ctil does not read)
(defstruct pt x y)
(let ((x (list 1 -2 1.5 2.5d0 "s" #\a 'sym :key '|a b| (vector 1 "v") (make-symbol "G"))))
  (let ((*print-readably* t))
    (format t "~S~%" x)
    (format t "~S~%" (equal (prin1-to-string x) (prin1-to-string (read-from-string (prin1-to-string x)))))))
(format t "[~S] [~S]~%" (make-hash-table) (make-pt :x 1 :y 2))
(let ((*print-readably* t))
  (format t "~S~%" (list 1 (make-hash-table) 3)))
(format t "not reached~%")
