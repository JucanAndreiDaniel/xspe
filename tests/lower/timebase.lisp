;; the PPU's time base on the deterministic scheduler (src/sys/ps3/lv2/sched.lisp,
;; ppu-timebase): mftb reads the virtual clock at the Cell's 79.8 MHz, so a
;; program reads the same values in every run, lowered and evaluated alike,
;; and the time base keeps pace with the clock its sleeps and timers use. The
;; program reads it, sleeps 1 ms (sys_timer_usleep), reads it, runs a loop
;; of 131072 turns, reads it, and reads its upper word (TBU); then the date
;; (sys_time_get_current_time), from 2026-01-01 00:00:00 UTC.
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *tb-asm*
    `(main-t
      (lis 30 4)
      (mftb 20 268) (std 20 #x100 30)
      (li 3 1000) ,@(syscall 141)
      (mftb 21 268) (std 21 #x108 30)
      (lis 5 2)
      t-loop
      (addi 5 5 -1) (cmpwi 5 0) (bne t-loop)
      (mftb 22 268) (std 22 #x110 30)
      (mftb 23 269) (std 23 #x118 30)
      (addi 3 30 #x120) (addi 4 30 #x128) ,@(syscall 145)
      (li 3 0) ,@(syscall 41))))

(defconstant tb-org #x30000)

(defmacro define-tb-program (name)
  `(define-words ,name ,(ppu-assemble *tb-asm* tb-org)))

(define-tb-program *tb-prog*)

(defmacro tb-label (label) (asm-label *tb-asm* label tb-org))

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(define-entry main "main" ()
  (sched-program *cpu* (tb-label main-t))
  (dotimes (i (length *tb-prog*))
    (mem-write 32 (+ tb-org (* 4 i)) (aref *tb-prog* i)))
  (sched-run *cpu* 100000000)
  (let ((t0 (mem-read 64 (+ prog-data #x100))) (t1 (mem-read 64 (+ prog-data #x108)))
        (t2 (mem-read 64 (+ prog-data #x110))) (tbu (mem-read 64 (+ prog-data #x118))))
    (declare (type (unsigned-byte 64) t0 t1 t2 tbu))
    (host-write-string "first read ") (host-write-udec t0) (host-newline)
    (host-write-string "across the 1 ms sleep ") (host-write-udec (- t1 t0))
    (host-write-string " ticks, at least 79800: ") (host-write-udec (if (>= (- t1 t0) 79800) 1 0)) (host-newline)
    (host-write-string "across the loop ") (host-write-udec (- t2 t1)) (host-write-string " ticks") (host-newline)
    (host-write-string "upper word as the last read's: ") (host-write-udec (if (= tbu (ash t2 -32)) 1 0))
    (host-newline)
    (host-write-string "the date, seconds since the Unix epoch: ") (host-write-udec (mem-read 64 (+ prog-data #x120)))
    (host-write-string ", nanoseconds ") (host-write-udec (mem-read 64 (+ prog-data #x128)))
    (host-newline)))

#-ctil (main)
