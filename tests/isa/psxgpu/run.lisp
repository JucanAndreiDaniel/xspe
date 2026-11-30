;; runs the entry of rastdiff.lisp under ctil --eval (the lowered program calls it
;; as main; ECL runs the file's own #-ctil (main))
(in-package :isa.psxgpu)
#+ctil (main)
