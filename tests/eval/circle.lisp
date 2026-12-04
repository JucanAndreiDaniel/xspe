;; SPDX-License-Identifier: GPL-3.0-or-later
;; *print-circle*: a label for each object that the printed object holds more
;; than once (a list, a tail, a string, an uninterned symbol), and #n= / #n#
;; read back to the same sharing (and against ECL under XSPE_ECL_ORACLE)
(let* ((a (list 1 2))
       (s (copy-seq "s"))
       (g (make-symbol "G"))
       (x (list a a (cons 3 a) s s g g (list 'quote a) (list 4 5))))
  (let ((*print-circle* t))
    (format t "~S~%" x)
    (let ((y (read-from-string (prin1-to-string x))))
      (format t "~S~%" (list (eq (first y) (second y)) (eq (first y) (cdr (third y)))
                             (eq (fourth y) (fifth y)) (eq (sixth y) (seventh y))
                             (eq (first y) (second (eighth y)))))
      (format t "~S~%" (equal (prin1-to-string x) (prin1-to-string y)))))
  ;; without it, the same object is printed at each place
  (format t "~S~%" x))
;; nothing held two times: no label
(let ((*print-circle* t))
  (format t "~S~%" (list (list 1 2) (list 1 2) "s" "s")))
;; the labels of one form
(format t "~S~%" (let ((y (read-from-string "(#1=(a b) #1# #2=(c . #1#) #2#)")))
                   (list (eq (first y) (second y)) (eq (third y) (fourth y)) (eq (cdr (third y)) (first y)))))
