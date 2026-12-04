;;;; workers.lisp - the SPU's plans searched in 4 workers (CTIL_WORKERS=4) and in ctil alone.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; GUEST-SEARCH gives each instruction to a worker (WORKER-MAP,
;;;; src/core/worker.lisp). Each plan, printed with its shared nodes
;;;; labelled, must be the same byte for byte as the plan of the search in
;;;; one process (*WORKERS* 1). The cover's memo table is shared by the
;;;; instructions whose fields have the same widths: a cover that met a cycle
;;;; is kept only for one cover from the top (tile.lisp, *COVER-SCRATCH*), so
;;;; LQX's plan does not change when FSM was searched before it in the same
;;;; process.

(in-package :isel)

(defparameter *names* (list 'isa.spu::a 'isa.spu::fsm 'isa.spu::shufb 'isa.spu::fa
                            'isa.spu::lqx 'isa.spu::stqd))

(defun printed (tilings)
  (let ((*package* (find-package :keyword)) (*print-circle* t) (*print-pretty* nil))
    (mapcar #'prin1-to-string tilings)))

(let ((one (printed (let ((*workers* 1)) (spu-x86-search *names*))))
      (many (printed (spu-x86-search *names*))))
  (format t "workers: ~D~%" (worker-count))
  (loop for name in *names*
        for a in one
        for b in many
        do (format t "~(~A~): ~:[differs~;the same~], ~D bytes~%" name (string= a b) (length a))))
