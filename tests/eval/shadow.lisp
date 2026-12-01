;; :shadow and :shadowing-import-from: a symbol of a used package shadowed by
;; a package that uses it, and preferred by a third that uses both

(defpackage :aa (:use :cl) (:export #:reg))
(defpackage :bb (:use :cl :aa) (:shadow #:reg) (:export #:reg))
(defpackage :cc (:use :cl :aa :bb) (:shadowing-import-from :bb #:reg))
(print (list (eq 'aa:reg 'bb:reg) (symbol-package 'bb::reg) (symbol-package 'cc::reg)))
(in-package :bb)
(print (symbol-package 'reg))
