;;;; runsndo.lisp - runs the entry of sndout.lisp under ctil --eval.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;; (the lowered program calls it as main; ECL runs the file's own #-ctil (main))
(in-package :sys.nds)
#+ctil (main)
