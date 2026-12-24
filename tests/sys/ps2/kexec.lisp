;;;; kexec.lisp - tests of the EE kernel HLE's ExecPS2: a program that starts the next one in memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A small EE program, assembled from the R5900's DEFMIPS encodings, run by
;;;; the machine's loop (src/sys/ps2/run.lisp) with the kernel of
;;;; src/os/ps2/ee/sys.lisp:
;;;;  - main creates a thread of a lower priority and starts it (it never
;;;;    runs before ExecPS2), adds and enables an INTC handler, then calls
;;;;    ExecPS2(second, gp #x1234, 2, {"a1", "bcd"});
;;;;  - the second program writes over the old argument strings, then calls
;;;;    SetupThread with an argument area: it gets argc 2 and the two
;;;;    strings, as Play!'s sc_ExecPS2 and sc_SetupThread give them; it runs
;;;;    in thread 1 with the gp ExecPS2 gave;
;;;;  - the old program's thread and handler are gone, INTC masked; then Exit.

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
(defconstant +second+ #x104000)
;; data at #x200000: +0 the sema param, +#x100 the thread param, +#x400 and +#x410 the argument strings, +#x500
;; argv, +#x600 results, +#x700 SetupThread's argument area, +#x800 the worker's mark
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *main*
    (isa.mips:mips-assemble
     :r5900
     '((lui 16 #x20)                                       ; s0 = #x200000
       ;; CreateThread(s0 + #x100): entry, stack #x300000, size #x1000, gp 0, priority 20
       (lui 8 #x10) (ori 8 8 #x1000) (sw 8 #x104 16)
       (lui 8 #x30) (sw 8 #x108 16) (addiu 8 0 #x1000) (sw 8 #x10C 16)
       (addiu 8 0 20) (sw 8 #x114 16)
       (addiu 4 16 #x100) (addiu 3 0 #x20) (syscall 0) (sw 2 #x608 16)
       ;; StartThread(it, 0): ready, after main
       (addiu 4 2 0) (addiu 5 0 0) (addiu 3 0 #x22) (syscall 0)
       ;; AddIntcHandler(9 timer 0, handler, 0, 0), EnableIntc(9)
       (addiu 4 0 9) (lui 5 #x10) (ori 5 5 #x2000) (addiu 6 0 0) (addiu 7 0 0)
       (addiu 3 0 #x10) (syscall 0) (sw 2 #x60C 16)
       (addiu 4 0 9) (addiu 3 0 #x14) (syscall 0)
       ;; argv: {s0 + #x400, s0 + #x410}
       (addiu 8 16 #x400) (sw 8 #x500 16) (addiu 8 16 #x410) (sw 8 #x504 16)
       ;; ExecPS2(second, #x1234, 2, argv)
       (lui 4 #x10) (ori 4 4 #x4000) (addiu 5 0 #x1234) (addiu 6 0 2) (addiu 7 16 #x500)
       (addiu 3 0 7) (syscall 0)
       ;; not reached
       (addiu 8 0 1) (sw 8 #x610 16)
       (addiu 3 0 4) (syscall 0))
     #x100000))
  (defparameter *worker*
    (isa.mips:mips-assemble
     :r5900
     '((lui 16 #x20) (addiu 8 0 1) (sw 8 #x800 16) (jr 31) (sll 0 0 0))
     #x101000))
  (defparameter *handler*
    (isa.mips:mips-assemble :r5900 '((jr 31) (addiu 2 0 0)) #x102000))
  (defparameter *second*
    (isa.mips:mips-assemble
     :r5900
     '((lui 16 #x20)
       (sw 0 #x400 16) (sw 0 #x410 16)                     ; the old strings gone
       (sw 28 #x600 16)                                    ; gp
       ;; SetupThread(0, -1, #x10000, s0 + #x700)
       (addiu 4 0 0) (addiu 5 0 -1) (lui 6 1) (addiu 7 16 #x700) (addiu 3 0 #x3C) (syscall 0)
       (addiu 3 0 #x2F) (syscall 0) (sw 2 #x604 16)        ; GetThreadId
       (addiu 3 0 4) (syscall 0))
     #x104000)))

(define-entry main "main" ()
  (put *main* +org+)
  (put *worker* +worker+)
  (put *handler* +handler+)
  (put *second* +second+)
  (ram-write32 #x200400 #x00003161)                       ; "a1"
  (ram-write32 #x200410 #x00646362)                       ; "bcd"

  (stage-reset)
  (isa.gs:gs-reset *gsm*)
  (setq *kern-log* 0 *fmt-verbose* 0)
  (kern-boot +org+ 0)
  (ps2-run 2000000 0 #xFFFFFFFFFFFFFFFF)

  (check "stopped at the exit" *run-stop* 1)
  (check "the old program's rest not run" (ram-read32 #x200610) 0)
  (check "the second program's gp: ExecPS2's" (ram-read32 #x200600) #x1234)
  (check "it runs in thread 1" (ram-read32 #x200604) 1)
  (check "SetupThread's argc" (ram-read32 #x200700) 2)
  (check "argv[0]: after argv's 0" (ram-read32 #x200704) #x200710)
  (check "argv[0]'s string kept, its 0" (logand (ram-read32 #x200710) #xFFFFFF) #x003161)
  (check "argv[1]: right after it" (ram-read32 #x200708) #x200713)
  (check "argv[1]'s string kept" (ram-read32 (ram-read32 #x200708)) #x00646362)
  (check "argv[2] 0" (ram-read32 #x20070C) 0)
  (check "the old thread deleted, never run" (+ (aref *thr-status* (ram-read32 #x200608)) (ram-read32 #x200800)) 0)
  (check "the old handler removed" (aref *h-kind* (ram-read32 #x20060C)) 0)
  (check "INTC masked" *intc-mask* 0)
  (check "nothing todo or unknown" (+ *kern-todo* *kern-unknown*) 0)
  nil)

#-ctil (main)
