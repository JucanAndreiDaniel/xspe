;; the kernel's tests lowered to C in the host mode (tests/sched/hostmode.lisp):
;; each guest thread a host thread, the SVCs under the machine lock, the
;; exclusives host compare-and-swaps. The four parts of kern.s print what
;; every interleaving gives; part 4 runs 20000 increments a thread.
(in-package :sys.horizon.kernel)

(define-entry main "main" ()
  (host-wmem-reserve +aspace-bits+)
  (kern-part 1 0)
  (kern-part 2 0)
  (kern-part 3 0)
  (kern-part 4 20000))

#-ctil (main)
