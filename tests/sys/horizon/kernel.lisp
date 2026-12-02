;; the kernel's tests in the deterministic mode (kernprog.lisp): the four
;; parts of kern.s, part 4 with 50 increments a thread
(in-package :sys.horizon.kernel)

(ref-host-file-slurp (kern-nro-path))
(kern-part 1 0)
(kern-part 2 0)
(kern-part 3 0)
(kern-part 4 50)
