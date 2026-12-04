;;;; iopwup.lisp - tests of iWakeupThread on the thread its interrupt came in, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An IRX made here (irx.lisp) whose start, in modload's thread, does what
;;;; a driver does that waits for an interrupt ([PS2SDK]
;;;; iop/kernel/src/thbase.c's WakeupThread and iWakeupThread): it takes its
;;;; own thread id, gives it to a handler of line 9 as its argument, and
;;;; runs on; the test raises the line while the thread still runs. The
;;;; handler calls iWakeupThread with the id of the thread it interrupted:
;;;; that is no error in an interrupt (there is no calling thread), and the
;;;; thread, not sleeping yet, counts a wakeup. Its SleepThread then returns
;;;; at once. From the thread itself, WakeupThread of its own id is
;;;; KE_ILLEGAL_THID.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defun logc (ch) (list (list 'addiu 4 0 (char-code ch)) '(:call logc)))

(defparameter *wup-items*
  `(start
    (addiu 29 29 -32) (sw 31 28 29)
    (:call GetThreadId) (:store 2 tid)
    (addiu 4 0 9) (addiu 5 0 1) (:la 6 h) (:load 7 tid) (:call RegisterIntrHandler) (:store 2 r-reg)
    (addiu 4 0 9) (:call EnableIntr)
    ;; it runs on until the handler has run
    spin (:load 8 h-ran) (beq 8 0 spin) (sll 0 0 0)
    ,@(logc #\r)
    (:call SleepThread) (:store 2 r-sleep)
    ,@(logc #\s)
    (:load 4 tid) (:call WakeupThread) (:store 2 r-self)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 0)
    ;; ---- the handler of line 9: iWakeupThread of its argument, the thread it interrupted
    h (addiu 29 29 -24) (sw 31 20 29)
    (:call iWakeupThread) (:store 2 h-ret)
    (addiu 8 0 1) (:store 8 h-ran)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (addiu 2 0 1)
    ;; ---- logc(a0): the next letter of the log
    logc (:load 8 logpos) (:la 9 logbuf) (addu 9 9 8) (sb 4 0 9) (addiu 8 8 1) (:store 8 logpos) (jr 31) (sll 0 0 0)
    (:import "intrman" #x0102 (4 RegisterIntrHandler) (6 EnableIntr))
    (:import "thbase" #x0101 (20 GetThreadId) (24 SleepThread) (25 WakeupThread) (26 iWakeupThread))
    tid 0 r-reg -1 h-ran 0 h-ret -1 r-sleep -1 r-self 0
    logpos 0 logbuf 0 0))

(defun iopwup-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *wup-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testU" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((at (l) (iop-ram (+ base (irx-label labels l))))
             (text-at (l n) (coerce (loop for i below n
                                          collect (code-char (ram-read8 (+ +iop-flat+ base (irx-label labels l) i))))
                                    'string)))
        (check "the module loads" id 1)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 2000)
        (check "the start has its handler on line 9 and runs on: nothing logged" (list (at 'r-reg) (at 'h-ran) (at 'logpos))
               '(0 0 0))
        (iop-intc-raise 9)
        (iop-run 2000)
        (check "the line raised while the thread runs: its handler's iWakeupThread of that thread is KE_OK"
               (list (at 'h-ran) (at 'h-ret)) '(1 0))
        (check "the wakeup was counted: the thread's SleepThread returns 0 at once, and it goes on"
               (list (text-at 'logbuf (at 'logpos)) (at 'r-sleep)) '("rs" 0))
        (check "WakeupThread of its own id from the thread: KE_ILLEGAL_THID" (at 'r-self) (wrap 32 +ke-illegal-thid+))
        (check "the start returned 0" (aref *iop-mod-start* 0) 0))))
  nil)

(iopwup-main)
