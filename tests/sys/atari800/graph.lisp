;;;; graph.lisp - the graph of src/isa/antic/picture.lisp against the processor's (tests/grv/rowsjudge.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isel)
(define-rows-judge atari800-judge :rows sys.atari800::antic-rows :states sys.atari800::atari800-picture)
