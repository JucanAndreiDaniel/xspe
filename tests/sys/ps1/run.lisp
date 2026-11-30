;; runs the entry of mdecdiff.lisp under ctil --eval (the lowered program calls it
;; as main; ECL runs the file's own #-ctil (main))
(in-package :sys.ps1)
#+ctil (main)
