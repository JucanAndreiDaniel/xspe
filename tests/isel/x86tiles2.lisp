;; 2: the file loaded (it sets *x86-tiles*): the same tiles
(in-package :isel)
(format t "~D tiles made, ~D in the build's file: ~:[they differ~;the same~]~%"
        (length *made-tiles*) (length *x86-tiles*) (equal *made-tiles* *x86-tiles*))
(format t "flag pairs: ~D~%" (count-if (lambda (tl) (and (consp (getf tl :op)) (eq (first (getf tl :op)) :cc))) *x86-tiles*))
