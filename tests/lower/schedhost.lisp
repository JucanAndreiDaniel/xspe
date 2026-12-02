;; the scheduler's programs of tests/sys/ps3/lv2/schedprg.lisp lowered to C
;; in the host mode (tests/sched/hostmode.lisp): each PPU thread a host
;; thread, the HLE under the machine lock (src/sched/host.lisp). The host
;; decides the interleaving, so only what every interleaving gives is
;; printed: how the run ended and what the threads computed.
(in-package :sys.ps3.lv2)

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defun show-stop ()
  (host-write-string "stop ")
  (host-write-dec *sched-stop*)
  (host-write-string " threads ")
  (host-write-udec *thr-created*)
  (host-newline))

(define-entry main "main" ()
  (sched-program *cpu* (prog-label main-a))
  (sched-run *cpu* 100000000)
  (show-stop)
  (show-word "join" (mem-read 32 (+ prog-data #x80)))
  (show-word "sum" (mem-read 64 (+ prog-data #x68)))
  (sched-program *cpu* (prog-label main-b))
  (sched-run *cpu* 100000000)
  (show-stop)
  (show-word "sum" (mem-read 64 (+ prog-data #x20)))
  (show-word "last receive" (mem-read 32 (+ prog-data #x48)))
  (show-word "sources" (mem-read 32 (+ prog-data #x4C)))
  (show-word "slept 3 ms at least"
             (if (>= (- (mem-read 64 (+ prog-data #x38)) (mem-read 64 (+ prog-data #x30))) 3000) 1 0))
  (sched-program *cpu* (prog-label main-c))
  (sched-run *cpu* 100000000)
  (show-stop)
  (show-word "count" (mem-read 32 (+ prog-data #x54)))
  (show-word "workers' sum" (+ (mem-read 64 (+ prog-data #x78)) (mem-read 64 (+ prog-data #x80))))
  ;; D (casprg.lisp): four threads, 20000 increments each with lwarx and
  ;; stwcx. in parallel: none lost (the ppc-cas switch)
  (show-word "atomic count" (run-program-d *cpu* 20000 100000000))
  (show-stop)
  ;; E (spucas.lisp): the same and an SPU with 20000 increments by getllar
  ;; and putllc on the same line: none lost (the line's stripe, spu-cas)
  (show-word "atomic count with the SPU" (run-program-e *cpu* 20000 20000 100000000))
  (show-stop))
