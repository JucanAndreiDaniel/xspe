;;;; sched.lisp - the scheduler: the PPU threads run in turn on the virtual clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (sched-run boot max) runs the process's threads for at most MAX
;;;; instructions in all and returns the number run, with the reason it
;;;; stopped in *SCHED-STOP* (the codes of the loader's ldr-run, plus
;;;; SCHED-STOP-DEADLOCK). The first call adopts BOOT, the ppu the loader
;;;; set the main thread up in, as thread slot 0. It is cooperative and
;;;; deterministic, on one host thread:
;;;;
;;;;   * A slice runs one ready thread for up to *SCHED-QUANTUM*
;;;;     instructions; it ends early when the thread blocks, yields, exits,
;;;;     starts or wakes a thread of higher priority, or when the next
;;;;     deadline is due.
;;;;   * The next thread is the ready one of highest priority (lowest LV2
;;;;     number), least recently run among equals, but not the thread that
;;;;     ran the last slice if another is ready. That models the Cell PPU's
;;;;     two hardware threads: the best two ready threads share the time,
;;;;     lower ones wait, as on LV2.
;;;;   * Between slices, waits whose deadline has passed end (CELL_ETIMEDOUT,
;;;;     or the end of a sleep) and due timers fire. When no thread is ready
;;;;     the clock jumps to the next deadline; with none, the run stops:
;;;;     SCHED-STOP-DEADLOCK if threads wait, SCHED-STOP-EXIT if none is left.
;;;;   * The SPUs the HLE runs (spu.lisp) run after each slice, as many
;;;;     instructions as it ran; with no thread ready they run alone, a
;;;;     quantum a turn, counted against MAX, the clock moving with them.
;;;;   * HLE traps and sc are dispatched here, as ldr-run does, to stop at
;;;;     what is not implemented; the call has run (r3 holds
;;;;     *HLE-UNIMPLEMENTED-RESULT*), so calling sched-run again goes on.

(in-package :sys.ps3.lv2)

(defconstant sched-stop-max-steps 0)
(defconstant sched-stop-exception 1)
(defconstant sched-stop-hle-todo 2)
(defconstant sched-stop-hle-unknown 3)
(defconstant sched-stop-syscall-todo 4)
(defconstant sched-stop-syscall-unknown 5)
(defconstant sched-stop-exit 6)          ; the process exited, or every thread did
(defconstant sched-stop-deadlock 7)      ; threads wait for something nothing will do
(defconstant sched-stop-running 255)

(defconstant sched-idle-max 100000)      ; clock jumps in a row without a ready thread

(declaim (type (unsigned-byte 64) *sched-quantum* *sched-ran* *sched-stamp*)
         (type (unsigned-byte 8) *sched-stop*)
         (type (unsigned-byte 32) *sched-last* *sched-insn* *sched-idle*))
(defparameter *sched-quantum* 10000)
(defparameter *sched-stop* 0)
(defparameter *sched-ran* 0)             ; instructions run by the current sched-run
(defparameter *sched-stamp* 0)           ; slices run, the "last run" order
(defparameter *sched-last* 64)           ; the slot of the last slice (64: none)
(defparameter *sched-insn* 0)            ; the last instruction word
(defparameter *sched-idle* 0)

;; a run loop pacing the machine to real time (src/run/pace.lisp) stops each
;; sched-run at this virtual time: the run returns (SCHED-STOP-MAX-STEPS) once
;; the clock reaches it, and an idle clock jumps no further than it
(declaim (type (unsigned-byte 64) *sched-until*))
(defparameter *sched-until* #xFFFFFFFFFFFFFFFF)

(defun sched-reset ()
  (setq *sched-stop* 0 *sched-ran* 0 *sched-stamp* 0 *sched-last* ppu-thread-max *sched-insn* 0
        *sched-idle* 0))

(defun ppu-copy-state (dst src)
  "copy every register of SRC into DST"
  (declare (type ppu dst src))
  (dotimes (i 32)
    (setf (aref (ppu-gpr dst) i) (aref (ppu-gpr src) i)
          (aref (ppu-fpr dst) i) (aref (ppu-fpr src) i)
          (aref (ppu-vr dst) i) (aref (ppu-vr src) i)))
  (setf (ppu-cr dst) (ppu-cr src) (ppu-lr dst) (ppu-lr src) (ppu-ctr dst) (ppu-ctr src)
        (ppu-xer dst) (ppu-xer src) (ppu-fpscr dst) (ppu-fpscr src) (ppu-vscr dst) (ppu-vscr src)
        (ppu-pc dst) (ppu-pc src) (ppu-npc dst) (ppu-npc src)
        (ppu-reserve-addr dst) (ppu-reserve-addr src) (ppu-reserve-valid dst) (ppu-reserve-valid src)
        (ppu-reserve-data dst) (ppu-reserve-data src) (ppu-vrsave dst) (ppu-vrsave src)
        (ppu-exc dst) (ppu-exc src) (ppu-fpx dst) (ppu-fpx src))
  nil)

(defun thread-exit-lr ()
  "where a thread's entry function returns to: sys_ppu_thread_exit(r3)"
  (hle-thunk-address (hle-index "sysPrxForUser" "sys_ppu_thread_exit")))

;;; ---- deadlines ------------------------------------------------------------------------------

(defun wait-timeout (w)
  "the deadline of waiting thread W has passed"
  (declare (type (unsigned-byte 32) w))
  (let ((kind (aref *thr-wait* w)))
    (cond ((= kind wait-sleep) (sched-wake w cell_ok))
          ((= kind wait-retry) (sched-resume w))
          ((= kind wait-lwmutex) (lwmutex-timeout w))
          ((= kind wait-lwcond) (lwcond-timeout w))
          ((= kind wait-cond) (cond-timeout w))
          ((= kind wait-eflag) (eflag-timeout w))
          (t (sched-wake w cell_etimedout)))))

(defun sched-expire (now)
  "end the waits due at NOW and fire the due timers"
  (declare (type (unsigned-byte 64) now))
  (dotimes (i ppu-thread-max)
    (when (and (= (aref *thr-state* i) thread-waiting) (<= (aref *thr-deadline* i) now))
      (wait-timeout i)))
  (timer-expire now))

(defun sched-next-deadline ()
  "the earliest deadline of a wait, a timer or the platform (plat.lisp), or
   NO-DEADLINE"
  (let ((next (min (timer-next-deadline) (plat-next-deadline))))
    (declare (type (unsigned-byte 64) next))
    (dotimes (i ppu-thread-max)
      (when (= (aref *thr-state* i) thread-waiting)
        (setq next (min next (aref *thr-deadline* i)))))
    next))

;;; ---- choosing and running ------------------------------------------------------------------------

(defun sched-runs-before (a b)
  "T when ready thread A runs before ready thread B"
  (declare (type (unsigned-byte 32) a b))
  (if (= (aref *thr-prio* a) (aref *thr-prio* b))
      (< (aref *thr-stamp* a) (aref *thr-stamp* b))
      (< (aref *thr-prio* a) (aref *thr-prio* b))))

(defun sched-pick ()
  "the thread to run next, or PPU-THREAD-MAX when none is ready"
  (let ((best ppu-thread-max) (last ppu-thread-max))
    (declare (type (unsigned-byte 32) best last))
    (dotimes (i ppu-thread-max)
      (when (= (aref *thr-state* i) thread-ready)
        (cond ((= i *sched-last*) (setq last i))
              ((or (= best ppu-thread-max) (sched-runs-before i best)) (setq best i)))))
    (if (= best ppu-thread-max) last best)))

(defun sched-waiting-p ()
  (dotimes (i ppu-thread-max nil)
    (when (= (aref *thr-state* i) thread-waiting) (return t))))

(defun sched-budget (max)
  "the instructions the next slice may run: a quantum, at most MAX, and no
   further than the next deadline"
  (declare (type (unsigned-byte 64) max))
  (let ((n (min *sched-quantum* max))
        (next (sched-next-deadline))
        (now (clock-now)))
    (when (and (/= next no-deadline) (> next now))
      (setq n (min n (max 1 (* (- next now) *clock-ipus*)))))
    n))

;; the ordinary (not HLE) instructions at pc, at most MAX (> 0) -> how many
;; ran. The interpreter steps one; the recompiler (src/rec, loaded after
;; this) redefines it to run a block of recompiled code. Blocks never hold
;; an HLE thunk or sc, so the slice still dispatches each of those itself.
(defun sched-step (cpu max)
  (declare (type ppu cpu) (type (unsigned-byte 64) max) (ignore max))
  (ppu-step cpu)
  1)

(defun sched-slice (slot budget)
  "run thread SLOT for at most BUDGET instructions -> the number run"
  (declare (type (unsigned-byte 32) slot) (type (unsigned-byte 64) budget))
  (let ((cpu (thr-cpu slot)) (n 0) (ran 1))
    (declare (type (unsigned-byte 64) n ran))
    (setq *thr-current* slot *sched-last* slot *sched-switch* 0 *sched-stamp* (+ *sched-stamp* 1))
    (setf (aref *thr-stamp* slot) *sched-stamp*)
    (when (= (aref *thr-fresh* slot) 1)
      (setf (aref *thr-fresh* slot) 0)
      (ppu-thread-setup-cpu cpu slot (thread-exit-lr)))
    (loop
      (when (or (>= n budget) (/= *sched-switch* 0) (/= *sched-stop* sched-stop-running)) (return))
      (setq ran 1)
      (let* ((pc (ppu-pc cpu)) (insn (mem-read 32 pc)) (k (hle-trap-index insn)))
        (setq *sched-insn* insn)
        (cond
          ((>= k 0)
           (setf (ppu-npc cpu) (wrap 64 (+ pc 4)))
           (let ((r (hle-call-index cpu k)))
             (setf (ppu-pc cpu) (ppu-npc cpu))
             (cond ((= r 1) (setq *sched-stop* sched-stop-hle-todo))
                   ((= r 2) (setq *sched-stop* sched-stop-hle-unknown)))))
          ((= (logand insn #xFC000002) #x44000002)      ; sc
           (setf (ppu-npc cpu) (wrap 64 (+ pc 4)))
           (let ((r (lv2-syscall cpu)))
             (setf (ppu-pc cpu) (ppu-npc cpu))
             (cond ((= r 1) (setq *sched-stop* sched-stop-syscall-todo))
                   ((= r 2) (setq *sched-stop* sched-stop-syscall-unknown)))))
          (t
           (setq ran (sched-step cpu (- budget n)))
           (when (/= (ppu-exc cpu) 0) (setq *sched-stop* sched-stop-exception))))
        (unless (= *watch-len* 0) (watch-check watch-ppu (ppu-thread-id slot) pc)))
      (setq n (+ n ran) *sched-steps* (wrap 64 (+ *sched-steps* ran)))
      (cond ((= *hle-stop* hle-stop-thread) (setq *hle-stop* hle-stop-none))
            ((= *hle-stop* hle-stop-process) (setq *sched-stop* sched-stop-exit))))
    (when (= *sched-profile* 1)
      (sched-profile-count (wrap 32 (ppu-pc cpu)) slot))
    n))

;;; ---- a guest profile: where slices end -----------------------------------------------------
;;; With *SCHED-PROFILE* 1, the pc each slice ends at is counted in a small
;;; open-addressed table: a thread that spins (polls a label, retries a
;;; lock) ends its slices at the same few addresses, and shows at the top.

(defconstant sched-profile-size 4096)
(declaim (type (unsigned-byte 8) *sched-profile*)
         (type (simple-array (unsigned-byte 32) (4096)) *sched-profile-pc*)
         (type (simple-array (unsigned-byte 32) (4096)) *sched-profile-n*)
         (type (simple-array (unsigned-byte 8) (4096)) *sched-profile-slot*))
(defparameter *sched-profile* 0)
(defparameter *sched-profile-pc* (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sched-profile-n* (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sched-profile-slot* (make-array 4096 :element-type '(unsigned-byte 8) :initial-element 0))

(defun sched-profile-count (pc slot)
  (declare (type (unsigned-byte 32) pc slot))
  (let ((h (logand (ash (wrap 32 (* pc 2654435761)) -20) (- sched-profile-size 1))))
    (dotimes (k 16)
      (let ((i (logand (+ h k) (- sched-profile-size 1))))
        (cond ((= (aref *sched-profile-n* i) 0)
               (setf (aref *sched-profile-pc* i) pc (aref *sched-profile-n* i) 1
                     (aref *sched-profile-slot* i) (wrap 8 slot))
               (return))
              ((= (aref *sched-profile-pc* i) pc)
               (setf (aref *sched-profile-n* i) (wrap 32 (+ (aref *sched-profile-n* i) 1)))
               (return)))))))

(defun sched-profile-report (least)
  "print the pcs where at least LEAST slices ended, with the thread"
  (declare (type (unsigned-byte 32) least))
  (dotimes (i sched-profile-size)
    (when (and (> (aref *sched-profile-n* i) 0) (>= (aref *sched-profile-n* i) least))
      (host-write-string "slices ")
      (host-write-udec (aref *sched-profile-n* i))
      (host-write-string " pc ")
      (host-write-hex (aref *sched-profile-pc* i) 8)
      (host-write-string " thread ")
      (host-write-hex (ppu-thread-id (aref *sched-profile-slot* i)) 8)
      (host-newline))))

(defun sched-current-cpu ()
  "the ppu of the running (or last run) thread"
  (thr-cpu *thr-current*))

(defun sched-report ()
  (host-write-string "sched: ")
  (host-write-udec *sched-ran*)
  (host-write-string " instructions, stop ")
  (host-write-dec *sched-stop*)
  (host-write-string ", clock ")
  (host-write-udec (clock-now))
  (host-write-string " us, threads created ")
  (host-write-udec *thr-created*)
  (host-write-string ", thread ")
  (host-write-hex (ppu-thread-current-id) 8)
  (host-write-string " pc ")
  (host-write-hex (ppu-pc (thr-cpu *thr-current*)) 8)
  (host-write-string " insn ")
  (host-write-hex *sched-insn* 8)
  (host-write-string " lr ")
  (host-write-hex (ppu-lr (thr-cpu *thr-current*)) 8)
  (host-newline)
  ;; the threads, when the run ends for another reason than a missing function
  (dotimes (i (if (or (< *sched-stop* sched-stop-hle-todo) (> *sched-stop* sched-stop-syscall-unknown))
                  ppu-thread-max
                  0))
    (unless (= (aref *thr-state* i) thread-free)
      (host-write-string "  thread ")
      (host-write-hex (ppu-thread-id i) 8)
      (host-write-string " state ")
      (host-write-dec (aref *thr-state* i))
      (host-write-string " wait ")
      (host-write-dec (aref *thr-wait* i))
      (host-write-string " on ")
      (host-write-hex (aref *thr-wobj* i) 3)
      (host-write-string " prio ")
      (host-write-dec (aref *thr-prio* i))
      (host-write-string " pc ")
      (host-write-hex (ppu-pc (thr-cpu i)) 8)
      (host-write-string " lr ")
      (host-write-hex (ppu-lr (thr-cpu i)) 8)
      (host-newline)))
  ;; the event queues holding events nobody took
  (dotimes (i obj-max)
    (when (and (= (aref *obj-kind* i) obj-equeue) (> (eq-count i) 0))
      (lib:say 0 "  equeue " (hex (obj-id i) 8) " (name " (hex (aref *obj-name* i) 16) ") holds " (udec (eq-count i))
               " events")))
  (spu-report)
  (gcm-report))

(defun sched-run (boot max)
  "run the process's threads for at most MAX instructions -> the number
   run; *SCHED-STOP* says why it stopped"
  (declare (type ppu boot) (type (unsigned-byte 64) max))
  (when (= *sched-adopt* 1)
    (ppu-copy-state (thr-cpu 0) boot)
    (setq *sched-adopt* 0))
  (setq *sched-stop* sched-stop-running *sched-ran* 0 *sched-idle* 0)
  (loop
    (when (= *hle-stop* hle-stop-process)
      (thread-kill-all)
      (setq *sched-stop* sched-stop-exit))
    (when (/= *sched-stop* sched-stop-running) (return))
    (when (or (>= *sched-ran* max) (>= (clock-now) *sched-until*))
      (setq *sched-stop* sched-stop-max-steps)
      (return))
    (let ((t0 (time-mark)))
      (plat-tick)                       ; the RSX, vblanks, audio, handlers
      (setq *time-plat* (+ *time-plat* (- (time-mark) t0))))
    (unless (= *time-log* 0) (time-flip-check))
    (unless (= *watch-len* 0) (watch-check watch-platform 0 0))
    (sched-expire (clock-now))
    (let ((slot (sched-pick)))
      (cond
        ((< slot ppu-thread-max)
         (setq *sched-idle* 0)
         (let* ((t0 (time-mark)) (n (sched-slice slot (sched-budget (- max *sched-ran*)))) (t1 (time-mark)))
           (setq *sched-ran* (+ *sched-ran* n))
           ;; the SPUs keep pace with the PPU (spu.lisp)
           (spu-tick (max n 1))
           (setq *time-ppu* (+ *time-ppu* (- t1 t0)) *time-spu* (+ *time-spu* (- (time-mark) t1)))))
        ((spu-busy-p)
         ;; only SPUs run: they count against MAX, and time passes with them
         (setq *sched-idle* 0)
         (let* ((t0 (time-mark)) (n (spu-tick spu-quantum)))
           (setq *sched-ran* (+ *sched-ran* n) *time-spu* (+ *time-spu* (- (time-mark) t0)))
           (clock-advance-to (+ (clock-now) (max 1 (floor n *clock-ipus*))))))
        (t
         (let ((next (sched-next-deadline)))
           (setq *sched-idle* (+ *sched-idle* 1))
           (cond ((and (/= next no-deadline) (< *sched-idle* sched-idle-max))
                  (clock-advance-to (min next *sched-until*)))
                 ((sched-waiting-p) (setq *sched-stop* sched-stop-deadlock))
                 (t (setq *sched-stop* sched-stop-exit))))))))
  (when (/= *sched-log* 0) (sched-report))
  *sched-ran*)
