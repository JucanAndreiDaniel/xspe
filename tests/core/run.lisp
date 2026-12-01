;; runs the entry of fltdiff.lisp under ctil --eval (the lowered program
;; calls it as main; ECL runs the file's own #-ctil (main), so not here again)
(in-package :core)
#+ctil (main)
