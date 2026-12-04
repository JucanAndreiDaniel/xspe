;;;; workesc.lisp - a function that leaves WORKER-MAP in a worker (CTIL_WORKERS=3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A RETURN-FROM to a block outside the map would take the worker out of
;;;; the map, and the worker would run the rest of this file too: the lines
;;;; after the map would print two times. The map stops with the item, and
;;;; ctil exits with 1.

(in-package :core)

(format t "before the map~%")
(let ((r (block out
           (worker-map (lambda (i)
                         (when (= i 5)
                           (return-from out :left))
                         i)
                       '(1 2 3 4 5 6 7)
                       :what "the test's search"))))
  (format t "the map gave ~S~%" r))
(format t "not reached~%")
