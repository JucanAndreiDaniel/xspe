;;;; ps1runs.lisp - generated CORE:CONCPLAN unit worker hooks and startup helpers for PS1.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps1)

(sched:define-unit-runs)

(defun ps1-units-start ()
  "select execution mode via CORE:CONCPLAN and start PS1-GPU / PS1-SPU worker threads when threaded wins"
  (ps1-gpu-thread-start)
  (ps1-spu-thread-start)
  nil)

(defun ps1-units-reset ()
  "drain and reset PS1 :STREAM unit rings"
  (units-rest)
  (ps1-gpu-stream-reset)
  (ps1-spu-stream-reset)
  nil)
