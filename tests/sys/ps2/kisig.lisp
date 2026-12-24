;;;; kisig.lisp - tests of the EE kernel HLE: an i-variant syscall (iSignalSema) switches no thread, nor does a syscall of a thread with interrupts disabled.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A small EE program, assembled from the R5900's DEFMIPS encodings, run by
;;;; the machine's loop (src/sys/ps2/run.lisp) with the kernel of
;;;; src/os/ps2/ee/sys.lisp:
;;;;  - main lowers its priority to 10, creates a semaphore and a thread of
;;;;    priority 1 that waits on it, then calls iSignalSema (-#x43), as a
;;;;    thread does with interrupts disabled, and writes a mark;
;;;;  - the thread, once it runs, keeps the mark it sees: 1, so it ran
;;;;    after main's mark, at main's next syscall (GetThreadId), not at
;;;;    iSignalSema; then SignalSema (#x42) from main switches at once;
;;;;  - main disables interrupts (DI) and calls SignalSema again: the thread
;;;;    runs only after main's mark 3, at main's syscall after EI.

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
;; data at #x200000: +0 the sema param, +#x100 the thread param, +#x200 the mark, +#x204 what the thread saw the
;; first time, +#x208 the second time, +#x210 the third time, +#x220 the semaphore
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *main*
    (isa.mips:mips-assemble
     :r5900
     '((addiu 4 0 0) (addiu 5 0 10) (addiu 3 0 #x29) (syscall 0) ; ChangeThreadPriority(self, 10)
       (lui 16 #x20)                                       ; s0 = #x200000
       ;; CreateSema(s0): count 0, max 2
       (addiu 8 0 2) (sw 8 4 16)
       (addiu 4 16 0) (addiu 3 0 #x40) (syscall 0) (addiu 17 2 0) (sw 17 #x220 16)
       ;; CreateThread(s0 + #x100): entry, stack #x300000, size #x1000, gp 0, priority 1; StartThread: it waits
       (lui 8 #x10) (ori 8 8 #x1000) (sw 8 #x104 16)
       (lui 8 #x30) (sw 8 #x108 16) (addiu 8 0 #x1000) (sw 8 #x10C 16)
       (addiu 8 0 1) (sw 8 #x114 16)
       (addiu 4 16 #x100) (addiu 3 0 #x20) (syscall 0)
       (addiu 4 2 0) (addiu 5 0 0) (addiu 3 0 #x22) (syscall 0)
       ;; iSignalSema(s1), then the mark
       (addiu 4 17 0) (addiu 3 0 -67) (syscall 0)
       (addiu 8 0 1) (sw 8 #x200 16)
       (addiu 3 0 #x2F) (syscall 0)                        ; GetThreadId: the thread runs here
       ;; SignalSema(s1): the thread runs at once, before the mark 2
       (addiu 4 17 0) (addiu 3 0 #x42) (syscall 0)
       (addiu 8 0 2) (sw 8 #x200 16)
       ;; DI, SignalSema(s1), the mark 3, EI: the thread runs at GetThreadId, after the mark
       (di) (addiu 4 17 0) (addiu 3 0 #x42) (syscall 0)
       (addiu 8 0 3) (sw 8 #x200 16)
       (ei) (addiu 3 0 #x2F) (syscall 0)
       (addiu 3 0 4) (syscall 0))
     #x100000))
  (defparameter *worker*
    (isa.mips:mips-assemble
     :r5900
     '((lui 16 #x20) (lw 17 #x220 16)
       (addiu 4 17 0) (addiu 3 0 #x44) (syscall 0)        ; WaitSema
       (lw 8 #x200 16) (sw 8 #x204 16)
       (addiu 4 17 0) (addiu 3 0 #x44) (syscall 0)        ; WaitSema again
       (lw 8 #x200 16) (sw 8 #x208 16)
       (addiu 4 17 0) (addiu 3 0 #x44) (syscall 0)        ; and a third time
       (lw 8 #x200 16) (sw 8 #x210 16)
       (jr 31) (sll 0 0 0))
     #x101000)))

(define-entry main "main" ()
  (put *main* +org+)
  (put *worker* +worker+)
  (ram-write32 #x200204 #xDEAD)
  (ram-write32 #x200208 #xDEAD)
  (ram-write32 #x200210 #xDEAD)

  (stage-reset)
  (isa.gs:gs-reset *gsm*)
  (setq *kern-log* 0 *fmt-verbose* 0)
  (kern-boot +org+ 0)
  (ps2-run 2000000 0 #xFFFFFFFFFFFFFFFF)

  (check "stopped at the exit" *run-stop* 1)
  (check "after iSignalSema the thread ran later: it saw main's mark" (ram-read32 #x200204) 1)
  (check "after SignalSema it ran at once: before the mark 2" (ram-read32 #x200208) 1)
  (check "after SignalSema with interrupts disabled it ran at the syscall after EI: it saw the mark 3"
         (ram-read32 #x200210) 3)
  (check "nothing todo or unknown" (+ *kern-todo* *kern-unknown*) 0)
  nil)

#-ctil (main)
