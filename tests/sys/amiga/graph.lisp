;;;; graph.lisp - the graph of src/isa/denise/picture.lisp against the processor's (tests/grv/rowsjudge.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isel)
(define-rows-judge amiga-judge :rows sys.amiga::denise-rows :states sys.amiga::amiga-picture)
