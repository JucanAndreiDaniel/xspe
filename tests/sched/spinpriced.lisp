;;;; spinpriced.lisp - price generic-cpu timed-wait spins at 5240 MHz for host-mode wait tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded right after core (and a build model) by a test of the host mode's
;;;; timed waits: the waits' spins priced as on a core whose clock
;;;; src/core/wait.lisp knows, the generic model's turns at Zen 4's 5240 MHz,
;;;; so that a guest's long timed wait plans a sleep and then a spin, as the
;;;; kit's do on such a core. What the resolute then says about this host's
;;;; own counter and MONITORX differs between hosts: the test leaves it out of
;;;; its comparison (STDERR_DROP, tests/lowcmp.cmake).
(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (unless (string= (cost-key *cost-cpu*) "GENERIC-CPU")
    (error "tests/sched/spinpriced.lisp: the CPU cost model is ~A, not the generic one it prices" *cost-cpu*))
  (let ((m (find-cost-model *cost-cpu*)))
    (setf (costm-props m) (list* :wait-clock-mhz 5240 (costm-props m)))))
