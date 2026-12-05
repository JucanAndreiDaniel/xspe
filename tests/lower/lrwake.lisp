;; program R of tests/sys/ps3/lv2/lrwake.lisp lowered to C on host threads: an
;; SPU sleeps 2000 times until a PPU thread's stwcx. takes its reservation.
;; It must reach its mark, and stores must have ended sleeps (the count's
;; value is the run's: only that there were some is printed).
(in-package :sys.ps3.lv2)

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(define-entry main "main" ()
  (show-word "the SPU's mark" (run-program-r *cpu* 2000 40000000000))
  (host-write-string "stop ")
  (host-write-dec *sched-stop*)
  (host-newline)
  (show-word "sleeps that a store ended" (if (> *spu-line-wakes* 0) 1 0)))
