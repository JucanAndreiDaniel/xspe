;; the watchdog's dump on host threads (src/sys/ps3/lv2/sched.lisp,
;; lv2-stall-report): asked for between runs, it is said in the run's next
;; turn (os-stall-dump), where the SPUs' units are at work, not parked as
;; every unit is between runs. Program F (four PPU threads and three SPUs
;; adding to one word) runs after the ask; dumphost.cmake reads the dump.
(in-package :sys.ps3.lv2)

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(define-entry main "main" ()
  (let ((now (if (lv2-stall-report) 1 0)))
    (host-write-string "asked now: ") (host-write-udec now) (host-newline))
  (show-word "atomic count with three SPUs" (run-program-f *cpu* 20000 20000 100000000))
  (host-write-string "asked still: ") (host-write-udec *sched-dump*) (host-newline))
