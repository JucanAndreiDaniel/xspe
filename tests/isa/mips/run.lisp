;; runs the entry of prog.lisp (delay.lisp, gtediff.lisp, cpudiff.lisp) under
;; ctil --eval (the lowered program calls it as main; ECL runs the file's own
;; #-ctil (main), so not here again)
(in-package :isa.mips)
#+ctil (main)
