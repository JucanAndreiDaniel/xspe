;;;; workunr.lisp - a result of WORKER-MAP that does not read back (CTIL_WORKERS=3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A result comes back to ctil as a printed form. A struct prints a form
;;;; that ctil does not read (and a hash table prints nothing), so the item
;;;; whose result holds one stops the map: the error names the work, the
;;;; item and the object, and ctil exits with 1.

(in-package :core)

(defstruct found at)

(worker-map (lambda (i)
              (if (= i 4)
                  (list i (make-found :at i))
                  (list i)))
            '(1 2 3 4 5 6 7)
            :what "the test's search")
(format t "not reached~%")
