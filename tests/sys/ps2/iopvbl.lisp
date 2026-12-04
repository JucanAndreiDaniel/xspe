;;;; iopvbl.lisp - tests of the IOP's VBLANK line: vblank's handler on it, then a module's, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An IRX made here (irx.lisp) whose start, in modload's thread of
;;;; priority 8:
;;;;  - starts thread W (priority 7), which waits for the VBLANK start
;;;;    (WaitVblankStart), and delays: the test raises line 0, and vblank's
;;;;    own handler on it readies W, which logs w;
;;;;  - then does what a console's ps2autotests program does
;;;;    ([PS2AUTOTESTS] kernel/iop/interrupt/register): ReleaseIntrHandler of
;;;;    line 0 takes vblank's handler away (0), a handler of its own goes on it
;;;;    (0) and a second one is refused (KE_FOUND_HANDLER), the line enabled;
;;;;    it waits on a semaphore that its handler signals: the test raises the
;;;;    line again, and the handler runs with its argument #xAAAA;
;;;;  - a null handler leaves the line free: registered twice (0, 0), refused
;;;;    after a handler (-104), and a handler after it takes the line (0); a
;;;;    release finds none after a null handler or a release (-105)
;;;;    ([PS2AUTOTESTS] kernel/iop/interrupt/release); line #xFFFFFFFF is no
;;;;    line (-101).

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defun logc (ch) (list (list 'addiu 4 0 (char-code ch)) '(:call logc)))

(defparameter *vbl-items*
  `(start
    (addiu 29 29 -32) (sw 31 28 29)
    (:la 4 semparam) (:call CreateSema) (:store 2 semid)
    (:la 4 thW) (:call CreateThread) (addu 4 2 0) (addiu 5 0 0) (:call StartThread)
    (:li 4 2000) (:call DelayThread)
    ,@(logc #\d)
    ;; the console's register test
    (:la 4 st) (:call CpuSuspendIntr)
    (addiu 4 0 0) (:call ReleaseIntrHandler) (:store 2 r-rel)
    (addiu 4 0 0) (:la 5 oi) (:call DisableIntr)
    (addiu 4 0 0) (addiu 5 0 0) (:la 6 h) (:li 7 #xAAAA) (:call RegisterIntrHandler) (:store 2 r-reg1)
    (addiu 4 0 0) (addiu 5 0 0) (:la 6 h) (:li 7 #xBBBB) (:call RegisterIntrHandler) (:store 2 r-reg2)
    (addiu 4 0 0) (:call EnableIntr)
    (:load 4 st) (:call CpuResumeIntr)
    (:load 4 semid) (:call WaitSema)
    ,@(logc #\s)
    (addiu 4 0 0) (:call ReleaseIntrHandler) (:store 2 r-rel2)
    (addiu 4 0 0) (:la 5 oi) (:call DisableIntr)
    ;; null handlers
    (addiu 4 0 0) (addiu 5 0 0) (addiu 6 0 0) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-n1)
    (addiu 4 0 0) (addiu 5 0 0) (addiu 6 0 0) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-n2)
    (addiu 4 0 0) (:call ReleaseIntrHandler) (:store 2 r-reln)
    (addiu 4 0 0) (addiu 5 0 0) (:la 6 h) (addiu 7 0 0) (:call RegisterIntrHandler)
    (addiu 4 0 0) (addiu 5 0 0) (addiu 6 0 0) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-n3)
    (addiu 4 0 0) (:call ReleaseIntrHandler)
    (addiu 4 0 0) (addiu 5 0 0) (addiu 6 0 0) (addiu 7 0 0) (:call RegisterIntrHandler)
    (addiu 4 0 0) (addiu 5 0 0) (:la 6 h) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-n4)
    (addiu 4 0 0) (:call ReleaseIntrHandler)
    (addiu 4 0 0) (:call ReleaseIntrHandler) (:store 2 r-relrel)
    (addiu 4 0 -1) (addiu 5 0 0) (:la 6 h) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-bad)
    (addiu 4 0 -1) (:call ReleaseIntrHandler) (:store 2 r-relbad)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 0)
    ;; ---- W: waits for the VBLANK start
    w (addiu 29 29 -24) (sw 31 20 29) (:call WaitVblankStart) ,@(logc #\w)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (sll 0 0 0)
    ;; ---- the module's handler of line 0: its argument kept, the semaphore signalled
    h (addiu 29 29 -24) (sw 31 20 29)
    (:store 4 h-arg) (:load 4 semid) (:call iSignalSema)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (addiu 2 0 1)
    ;; ---- logc(a0): the next letter of the log
    logc (:load 8 logpos) (:la 9 logbuf) (addu 9 9 8) (sb 4 0 9) (addiu 8 8 1) (:store 8 logpos) (jr 31) (sll 0 0 0)
    (:import "intrman" #x0102 (4 RegisterIntrHandler) (5 ReleaseIntrHandler) (6 EnableIntr) (7 DisableIntr)
             (17 CpuSuspendIntr) (18 CpuResumeIntr))
    (:import "thsemap" #x0101 (4 CreateSema) (7 iSignalSema) (8 WaitSema))
    (:import "thbase" #x0101 (4 CreateThread) (6 StartThread) (33 DelayThread))
    (:import "vblank" #x0101 (4 WaitVblankStart))
    semparam 0 0 0 1
    thW #x02000000 0 (:ptr w) #x800 7
    semid 0 st 0 oi 0 h-arg 0
    r-rel 0 r-reg1 0 r-reg2 0 r-rel2 0 r-n1 0 r-n2 0 r-reln 0 r-n3 0 r-n4 0 r-relrel 0 r-bad 0 r-relbad 0
    logpos 0 logbuf 0 0))

(defun iopvbl-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *vbl-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testV" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((at (l) (iop-ram (+ base (irx-label labels l))))
             (text-at (l n) (coerce (loop for i below n
                                          collect (code-char (ram-read8 (+ +iop-flat+ base (irx-label labels l) i))))
                                    'string)))
        (check "the module loads" id 1)
        (check "line 0 holds vblank's handler at the kernel's start" (/= (aref *iop-intr-func* 0) 0) t)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 20000)
        (check "W waits for the VBLANK start, the start delays: nothing logged" (at 'logpos) 0)
        (iop-intc-raise 0)
        (iop-run 20000)
        (check "the VBLANK start: vblank's handler readies W" (text-at 'logbuf (at 'logpos)) "w")
        (iop-run 100000)
        (check "the start's delay ended; it waits on its semaphore" (text-at 'logbuf (at 'logpos)) "wd")
        (check "ReleaseIntrHandler of line 0: 0; its own handler 0, a second KE_FOUND_HANDLER"
               (list (at 'r-rel) (at 'r-reg1) (at 'r-reg2)) (list 0 0 (wrap 32 -104)))
        (iop-intc-raise 0)
        (iop-run 100000)
        (check "the VBLANK start calls the module's handler, its argument #xAAAA; the start goes on, its release 0"
               (list (at 'h-arg) (text-at 'logbuf (at 'logpos)) (at 'r-rel2)) (list #xAAAA "wds" 0))
        (check "null handlers: 0, 0, -104 after a handler, 0 for a handler after one"
               (list (at 'r-n1) (at 'r-n2) (at 'r-n3) (at 'r-n4)) (list 0 0 (wrap 32 -104) 0))
        (check "a release after a null handler, after a release: KE_NOTFOUND_HANDLER"
               (list (at 'r-reln) (at 'r-relrel)) (list (wrap 32 -105) (wrap 32 -105)))
        (check "line #xFFFFFFFF: KE_ILLEGAL_INTRCODE to both"
               (list (at 'r-bad) (at 'r-relbad)) (list (wrap 32 -101) (wrap 32 -101)))
        (check "the start returned 0" (aref *iop-mod-start* 0) 0))))
  nil)

(iopvbl-main)
