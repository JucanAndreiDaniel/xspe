;;;; workerr.lisp - a worker of WORKER-MAP that fails (CTIL_WORKERS=3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The error stops the map. It names the work, the worker, the items of its
;;;; slice and the worker's own error, and ctil exits with 1.

(in-package :core)

(worker-map (lambda (i)
              (when (= i 5)
                (error "no plan for ~D" i))
              i)
            '(1 2 3 4 5 6 7)
            :what "the test's search")
(format t "not reached~%")
