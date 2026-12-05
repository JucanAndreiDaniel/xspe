;; program L of tests/sys/ps3/lv2/lwmprg.lisp lowered to C: four threads,
;; four adds a round under one lwmutex, none lost. tests/CMakeLists.txt runs
;; it three ways: lower_lwmutex on the deterministic scheduler (no build
;; model), lower_lwmutex_host on host threads with every call under the
;; machine lock (tests/sched/hostmode.lisp), lower_lwmutex_weak on host
;; threads in a build that weakens the lock (tests/sched/hostweak.lisp),
;; where the uncontended calls run without it: the last line says whether
;; any did. The host decides the interleaving, so only what every
;; interleaving gives is printed.
(in-package :sys.ps3.lv2)

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(define-entry main "main" ()
  (let ((n (if (sched-host-mode-p) 5000 300)))
    (declare (type (unsigned-byte 32) n))
    (show-word "rounds a thread" n)
    ;; the budget is far above what the rounds need: a run on few CPUs, where a waiting thread retries
    ;; many times before the owner runs again, must still reach its end
    (show-word "count" (run-program-l *cpu* n 1000000000000)))
  (host-write-string "stop ")
  (host-write-dec *sched-stop*)
  (host-write-string " threads ")
  (host-write-udec *thr-created*)
  (host-newline)
  (show-program-l)
  (show-word "calls done without the machine lock" (if (> (lwm-weak-calls) 0) 1 0)))

#-ctil (main)
