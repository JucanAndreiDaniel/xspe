;;;; iopstk.lisp - tests of what StartThread leaves on a thread's stack, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An IRX made here (irx.lisp) whose start creates a thread of a higher
;;;; priority with #x500 bytes of stack and starts it with argument #x77.
;;;; The thread's function keeps its sp and fp, reads the word #x3C under
;;;; its sp as a function with a frame of 88 bytes reads the local at
;;;; 28(fp), and returns. [PS2SDK] iop/system/threadman (thbase.c
;;;; CreateThread and StartThread, thcommon.c thread_init_and_start):
;;;; CreateThread fills the stack with #xFF but its last #x30 bytes;
;;;; StartThread zeroes the #xB8 bytes at the stack's end and writes the
;;;; thread's first register context there (38 words: -2, at ... t9, two
;;;; more, gp, sp, fp, ra, hi, lo, sr, pc, I_CTRL, one more), and the thread
;;;; starts with sp and fp after those words, #x20 under the end. So the
;;;; first frames lie over the context: that local is its s7, 0.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defparameter *stk-items*
  `(start
    (addiu 29 29 -32) (sw 31 28 29)
    (:la 4 thT) (:call CreateThread) (:store 2 tid)
    (addu 4 2 0) (:la 5 info) (:call ReferThreadStatus)
    (:load 4 tid) (addiu 5 0 #x77) (:call StartThread) (:store 2 r-start)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 0)
    ;; ---- the thread: no frame of its own, so its stack stays as StartThread left it
    t (:store 29 t-sp) (:store 30 t-fp) (:store 4 t-arg) (:store 31 t-ra)
    (lw 8 -60 29) (:store 8 t-local)
    (jr 31) (sll 0 0 0)
    (:import "thbase" #x0101 (4 CreateThread) (6 StartThread) (22 ReferThreadStatus))
    thT #x02000000 0 (:ptr t) #x500 4
    tid 0 r-start -1 t-sp 0 t-fp 0 t-arg 0 t-ra 0 t-local -1
    info 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0))

(defun iopstk-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *stk-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testK" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((at (l) (iop-ram (+ base (irx-label labels l)))))
        (check "the module loads" id 1)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 2000)
        (let* ((stack (iop-ram (+ base (irx-label labels 'info) 16))) (size (iop-ram (+ base (irx-label labels 'info) 20)))
               (end (+ stack size)) (regs (- end #xB8)))
          (check "the thread started and ran: StartThread 0, its argument, a stack of #x500 bytes"
                 (list (at 'r-start) (at 't-arg) size) '(0 #x77 #x500))
          (check "its sp and fp at the start: #x20 under the stack's end" (list (- end (at 't-sp)) (- end (at 't-fp))) '(#x20 #x20))
          (check "the local at 28(fp) of a first frame of 88 bytes: 0, not the stack's fill" (at 't-local) 0)
          (check "under the context, the fill; the context's first word -2" (list (iop-ram (- regs 4)) (iop-ram regs))
                 '(#xFFFFFFFF #xFFFFFFFE))
          (check "the context's a0, sp, fp" (list (iop-ram (+ regs #x10)) (- end (iop-ram (+ regs #x74))) (- end (iop-ram (+ regs #x78))))
                 '(#x77 #x20 #x20))
          (check "its ra where the thread's function returns to, its sr, pc and I_CTRL"
                 (list (= (iop-ram (+ regs #x7C)) (at 't-ra)) (iop-ram (+ regs #x88))
                       (= (iop-ram (+ regs #x8C)) (+ base (irx-label labels 't))) (iop-ram (+ regs #x90)))
                 '(t #x404 t 1))
          (check "every other word of the context 0"
                 (loop for k below 46
                       unless (member k '(0 4 28 29 30 31 34 35 36))
                         sum (iop-ram (+ regs (* 4 k))))
                 0)
          (check "the thread returned and is gone; the start returned 0"
                 (list (aref *ithr-status* (iop-thr-id (at 'tid))) (aref *iop-mod-start* 0)) (list +ths-dormant+ 0))))))
  nil)

(iopstk-main)
