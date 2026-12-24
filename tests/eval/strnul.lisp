;;;; strnul.lisp - a NUL character is a character: CONCATENATE keeps it, from a string, a list and a character.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(defun show (s)
  (print (list (length s) (map 'list #'char-code s))))
(show (concatenate 'string "ab" (string (code-char 0)) "c"))
(show (concatenate 'string (list #\a (code-char 0)) (string (code-char 0))))
(defmacro at-transpile-time ()
  (list 'quote (length (concatenate 'string "ab" (string (code-char 0))))))
(print (at-transpile-time))
