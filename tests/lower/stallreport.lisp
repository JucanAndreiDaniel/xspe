;; the watchdog's dump on the PS3 (src/sys/ps3/lv2/sched.lisp, lv2-stall-report)
;; for a program built to livelock: the main thread takes an lwmutex, starts a
;; thread that waits for it and one that sleeps 10 s, and spins on a branch to
;; itself for ever. After 2M instructions the dump names each thread's state,
;; what it waits on, its pc and its last call.
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *sr-asm*
    `(main-s
      (lis 30 4)
      (addi 3 30 0) (addi 4 30 #x30) ,@(hcall "sys_lwmutex_create")
      (addi 3 30 0) (li 4 0) ,@(hcall "sys_lwmutex_lock")
      (addi 3 30 #x60) (addi 4 30 #x70) (li 5 0) (li 6 500) (lis 7 1) (li 8 1) (addi 9 30 #x90)
      ,@(hcall "sys_ppu_thread_create")
      (addi 3 30 #x68) (addi 4 30 #xA8) (li 5 0) (li 6 600) (lis 7 1) (li 8 1) (addi 9 30 #x90)
      ,@(hcall "sys_ppu_thread_create")
      s-spin
      (b s-spin)

      s-locker
      (lis 30 4)
      (addi 3 30 0) (li 4 0) ,@(hcall "sys_lwmutex_lock")
      s-locked
      (b s-locked)

      s-sleeper
      (lis 3 #x98) (ori 3 3 #x9680) ,@(syscall 141)
      (b s-sleeper))))

(defconstant sr-org #x30000)

(defmacro define-sr-program (name)
  `(define-words ,name ,(ppu-assemble *sr-asm* sr-org)))

(define-sr-program *sr-prog*)

(defmacro sr-label (label) (asm-label *sr-asm* label sr-org))

(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(define-entry main "main" ()
  (sched-program *cpu* (sr-label main-s))
  (dotimes (i (length *sr-prog*))
    (mem-write 32 (+ sr-org (* 4 i)) (aref *sr-prog* i)))
  (mem-write 32 (+ prog-data #x70) (sr-label s-locker))
  (mem-write 32 (+ prog-data #xA8) (sr-label s-sleeper))
  (sched-run *cpu* 2000000)
  (host-write-string "ran ") (host-write-udec *sched-ran*) (host-write-string " instructions; the dump:")
  (host-newline)
  (lv2-stall-report))

#-ctil (main)
