;;;; kern.lisp - tests of the EE kernel HLE: threads, semaphores, the scheduler, interrupt handlers, timers, the custom syscall table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Small EE programs, assembled from the R5900's DEFMIPS encodings, run by
;;;; the machine's loop (src/sys/ps2/run.lisp) with the kernel of
;;;; src/os/ps2/ee/kern.lisp and sys.lisp:
;;;;  - main lowers its priority to 10, creates a semaphore and a thread of priority 1
;;;;    (higher priority), starts it (it runs at once: it preempts main) and
;;;;    waits on the semaphore; the thread stores 6 * its argument, signals,
;;;;    and returns (ExitThread through the exit stub); main reads the value;
;;;;  - main adds an INTC handler for timer 0, enables the line, programs
;;;;    timer 0 (BUSCLK, compare 100, ZRET, CMPE) and spins until the
;;;;    handler has run three times (it counts, clears EQUF, and leaves
;;;;    Status with IE clear as a handler in the kernel's memory may: the
;;;;    interrupted thread has its own Status back);
;;;;  - SetSyscall installs a function as syscall #x80, which main then
;;;;    calls: it runs as a call, its result in v0, ra kept, with Status's
;;;;    EXL set (it keeps the Status it sees); main's Status after it is
;;;;    as before (EXL clear);
;;;;  - then Exit.

(in-package :sys.ps2)

(declaim (type (unsigned-byte 32) *fails*))
(defparameter *fails* 0)

(defmacro check (label got want)
  `(let ((g ,got) (w ,want))
     (if (= g w)
         (progn (host-write-string ,(format nil "ok ~A" label)) (host-newline))
         (progn (setq *fails* (+ *fails* 1))
                (host-write-string ,(format nil "FAIL ~A: got " label)) (host-write-hex g 8)
                (host-write-string " want ") (host-write-hex w 8) (host-newline)))))

(defmacro put (words org)
  `(progn ,@(loop for w in (symbol-value words) for a from (symbol-value org) by 4
                  collect `(ram-write32 ,a ,w))))

(defconstant +org+ #x100000)
(defconstant +worker+ #x101000)
(defconstant +handler+ #x102000)
(defconstant +custom+ #x103000)
;; data at #x200000: +0 the sema param, +#x100 the thread param, +#x200 results, +#x300 the counter
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *main*
    (isa.mips:mips-assemble
     :r5900
     '((addiu 4 0 0) (addiu 5 0 10) (addiu 3 0 #x29) (syscall 0) ; ChangeThreadPriority(self, 10)
       (lui 16 #x20)                                       ; s0 = #x200000
       ;; CreateSema(s0 + 0): count 0, max 1, init 0 (zeros but max)
       (addiu 8 0 1) (sw 8 4 16)
       (addiu 4 16 0) (addiu 3 0 #x40) (syscall 0) (addiu 17 2 0)       ; s1 = the semaphore
       (sw 17 #x220 16)                                                  ; for the worker
       ;; CreateThread(s0 + #x100): entry, stack #x300000, size #x1000, gp 0, priority 1
       (lui 8 #x10) (ori 8 8 #x1000) (sw 8 #x104 16)
       (lui 8 #x30) (sw 8 #x108 16) (addiu 8 0 #x1000) (sw 8 #x10C 16)
       (addiu 8 0 1) (sw 8 #x114 16)
       (addiu 4 16 #x100) (addiu 3 0 #x20) (syscall 0) (addiu 18 2 0)   ; s2 = the thread
       ;; StartThread(s2, 7): it runs before main goes on
       (addiu 4 18 0) (addiu 5 0 7) (addiu 3 0 #x22) (syscall 0)
       (lw 8 #x200 16) (sw 8 #x204 16)                    ; what the thread stored, seen at once
       ;; WaitSema(s1): already signalled
       (addiu 4 17 0) (addiu 3 0 #x44) (syscall 0) (sw 2 #x208 16)
       ;; AddIntcHandler(9 timer 0, handler, 0, 0), EnableIntc(9)
       (addiu 4 0 9) (lui 5 #x10) (ori 5 5 #x2000) (addiu 6 0 0) (addiu 7 0 0)
       (addiu 3 0 #x10) (syscall 0) (sw 2 #x20C 16)
       (addiu 4 0 9) (addiu 3 0 #x14) (syscall 0)
       ;; timer 0: COMP 100, MODE CLKS 0 | ZRET | CUE | CMPE
       (lui 9 #x1000) (addiu 8 0 100) (sw 8 #x20 9) (sw 0 0 9) (addiu 8 0 #x1C0) (sw 8 #x10 9)
       spin (lw 8 #x300 16) (sltiu 8 8 3) (bne 8 0 spin) (sll 0 0 0)
       (sw 0 #x10 9)                                       ; the timer stops
       ;; SetSyscall(#x80, custom), then syscall #x80 with a0 20
       (addiu 4 0 #x80) (lui 5 #x10) (ori 5 5 #x3000) (addiu 3 0 #x74) (syscall 0)
       (addiu 31 0 #x1234) (addiu 4 0 20) (addiu 3 0 #x80) (syscall 0)
       (sw 2 #x210 16) (sw 31 #x214 16) (mfc0 8 12) (sw 8 #x228 16)
       ;; GetThreadId, then Exit
       (addiu 3 0 #x2F) (syscall 0) (sw 2 #x218 16)
       (addiu 3 0 4) (syscall 0))
     #x100000))
  (defparameter *worker*
    (isa.mips:mips-assemble
     :r5900
     '((lui 16 #x20) (lw 17 #x220 16)                         ; a thread starts with a0 alone set
       (addiu 8 0 6) (mult 8 4 8) (sw 8 #x200 16)               ; 6 * the argument
       (addiu 3 0 #x2F) (syscall 0) (sw 2 #x21C 16)             ; its id
       (addiu 4 17 0) (addiu 3 0 #x42) (syscall 0)                ; SignalSema
       (jr 31) (sll 0 0 0))
     #x101000))
  (defparameter *handler*
    (isa.mips:mips-assemble
     :r5900
     '((lui 8 #x20) (lw 9 #x300 8) (addiu 9 9 1) (sw 9 #x300 8)   ; count
       (lui 8 #x1000) (lw 9 #x10 8) (sw 9 #x10 8)                  ; MODE written back: EQUF cleared
       ;; Status and #xFFE4: IE, EXL and KSU clear, as [PS2SDK] srcfile's ResumeIntrDispatch leaves it
       (mfc0 9 12) (addiu 10 0 -28) (and 9 9 10) (mtc0 9 12)
       (jr 31) (addiu 2 0 0))
     #x102000))
  (defparameter *custom*
    (isa.mips:mips-assemble :r5900 '((mfc0 8 12) (lui 9 #x20) (sw 8 #x224 9) (jr 31) (addiu 2 4 22)) #x103000)))

(define-entry main "main" ()
  (put *main* +org+)
  (put *worker* +worker+)
  (put *handler* +handler+)
  (put *custom* +custom+)
  
  (stage-reset)
  (isa.gs:gs-reset *gsm*)
  (setq *kern-log* 0 *fmt-verbose* 0)
  (kern-boot +org+ 0)
  (ps2-run 2000000 0 #xFFFFFFFFFFFFFFFF)
  
  (check "stopped at the exit" *run-stop* 1)
  (check "the thread ran first: 6 * 7" (ram-read32 #x200204) 42)
  (check "the thread's id" (ram-read32 #x20021C) 2)
  (check "WaitSema returned the semaphore" (ram-read32 #x200208) (ram-read32 #x200220))
  (check "the handler's id" (min 1 (ram-read32 #x20020C)) 1)
  (check "the handler ran three times" (ram-read32 #x200300) 3)
  (check "Status after the handlers: the thread's, IE set" (aref (mips-cop0 *ee*) 12) #x70030C01)
  (check "custom syscall: v0" (ram-read32 #x200210) 42)
  (check "custom syscall: ra kept" (ram-read32 #x200214) #x1234)
  (check "custom syscall: its function runs with EXL set" (logand (ram-read32 #x200224) 2) 2)
  (check "custom syscall: Status after it as before, EXL clear" (ram-read32 #x200228) #x70030C01)
  (check "GetThreadId in main" (ram-read32 #x200218) 1)
  (check "the thread exited: dormant" (aref *thr-status* 2) 16)
  (check "nothing todo or unknown" (+ *kern-todo* *kern-unknown*) 0)
  ;; a syscall that nothing answers is counted and said by its declared name (os/ps2/svc.lisp), an i-variant by its
  ;; negative number, one that is not declared by its number alone; one that is to do says so at --log 1
  (ps2-syscall-dispatch #x83 #x83)
  (ps2-syscall-dispatch #x87 (- #x87))
  (ps2-syscall-dispatch #x90 #x90)
  (check "three unknown syscalls counted" *kern-unknown* 3)
  (check "the last one's v0" (gpr32 (ee-res-reg 0)) 0)
  (setq *kern-log* 1)
  (ps2-syscall-dispatch 6 6)
  (setq *kern-log* 0)
  (check "one to do counted" *kern-todo* 1)
  (say 0 "instructions " (udec *ee-insns*) " syscalls " (udec *kern-syscalls*) " cycles " (udec *ee-cycles*))
  nil)

#-ctil (main)
