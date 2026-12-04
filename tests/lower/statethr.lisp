;;;; statethr.lisp - a PS3 save state holds the thread machinery: the threads, their waits and the clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Program B of tests/sys/ps3/lv2/schedprg.lisp (main sends three events 1 ms apart, sleeping between, and a
;;;; receiver takes them and stops on a 5 ms receive timeout) runs to 1500 us on the deterministic scheduler: main
;;;; sleeps, the receiver waits on its queue. The PS3's state (define-lv2-state, as src/sys/ps3/main.lisp declares
;;;; it) is saved (statethr.c); a new process has no thread and its clock at 0; the state loaded puts the threads,
;;;; their waits and deadlines and the clock back, and the run goes on to the end as the run that saved it would
;;;; (lower_sched's program B: 7003 us).
(in-package :core)
(defhost host-test-save () nil nil)
(defhost host-test-load () nil nil)

(in-package :sys.ps3.lv2)

(define-lv2-state)

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defun show-threads (label)
  "LABEL, then the first four slots' state, wait and deadline (- for none), and the clock in instructions' time"
  (host-write-string label)
  (dotimes (i 4)
    (host-write-string " | ")
    (host-write-udec (aref *thr-state* i))
    (host-write-string " ")
    (host-write-udec (aref *thr-wait* i))
    (host-write-string " ")
    (if (= (aref *thr-deadline* i) no-deadline)
        (host-write-string "-")
        (host-write-udec (aref *thr-deadline* i))))
  (host-write-string " | clock ")
  (host-write-udec (clock-steps))
  (host-newline))

(define-entry main "main" ()
  (sched-program *cpu* (prog-label main-b))
  (setq *sched-until* 1500)
  (sched-run *cpu* 1000000)
  (show-threads "at 1500 us:")
  (core::host-test-save)
  (hle-reset)
  (show-threads "a new process:")
  (core::host-test-load)
  (show-threads "the state loaded:")
  (setq *sched-until* #xFFFFFFFFFFFFFFFF)
  (sched-run *cpu* 1000000)
  (show-run)
  (show-word "elapsed" (- (mem-read 64 (+ prog-data #x38)) (mem-read 64 (+ prog-data #x30)))))

#-ctil (main)
