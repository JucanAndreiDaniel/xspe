;;;; iopth2.lisp - tests of thbase's answers as a console's, from ps2autotests' thread programs, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One IRX made here (irx.lisp) whose start, in modload's thread of
;;;; priority 8, does what ps2autotests' kernel/iop/thread programs do and
;;;; keeps each result; the values wanted are the console's, from their
;;;; .expected files [PS2AUTOTESTS]:
;;;;  - create: CreateThread with a stack size of #xFFFFFFFF (-400, the
;;;;    rounding to 256 wraps), TH_NO_FILLSTACK and TH_CLEAR_STACK (-401),
;;;;    priorities 0 and 127 (-403);
;;;;  - stat: thread L (priority 9) created: its current priority is 0 until
;;;;    it starts, 9 after;
;;;;  - delete: DeleteThread of TH_SELF (-406), of its own id (-414).

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defun logc (ch) (list (list 'addiu 4 0 (char-code ch)) '(:call logc)))

(defun create (param result)
  "CreateThread(PARAM), its result kept at RESULT"
  `((:la 4 ,param) (:call CreateThread) (:store 2 ,result)))

(defparameter *th2-items*
  `(start
    (addiu 29 29 -32) (sw 31 28 29)
    ;; ---- create
    ,@(create 'thHuge 'r-huge)
    ,@(create 'thNoFill 'r-nofill) ,@(create 'thClear 'r-clear) ,@(create 'thPrio0 'r-prio0)
    ,@(create 'thPrio127 'r-prio127)
    ;; ---- stat: L's current priority before and after its start
    ,@(create 'thL 'lid)
    (:load 4 lid) (:la 5 info) (:call ReferThreadStatus) (:load 8 info-prio) (:store 8 l-prio0)
    (:load 4 lid) (addiu 5 0 0) (:call StartThread)
    (:load 4 lid) (:la 5 info) (:call ReferThreadStatus) (:load 8 info-prio) (:store 8 l-prio1)
    ;; ---- delete
    (addiu 4 0 0) (:call DeleteThread) (:store 2 r-del-self)
    (:call GetThreadId) (:store 2 myid) (addu 4 2 0) (:call DeleteThread) (:store 2 r-del-mine)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 0)
    ;; ---- L, M: nothing
    l (jr 31) (sll 0 0 0)
    ;; ---- logc(a0): the next letter of the log
    logc (:load 8 logpos) (:la 9 logbuf) (addu 9 9 8) (sb 4 0 9) (addiu 8 8 1) (:store 8 logpos) (jr 31) (sll 0 0 0)
    (:import "thbase" #x0101 (4 CreateThread) (5 DeleteThread) (6 StartThread) (20 GetThreadId)
             (22 ReferThreadStatus))
    ;; iop_thread_t: attr, option, entry, stack size, priority
    thHuge #x02000000 0 (:ptr l) #xFFFFFFFF 10
    thNoFill #x00100000 0 (:ptr l) #x800 10
    thClear #x00200000 0 (:ptr l) #x800 10
    thPrio0 #x02000000 0 (:ptr l) #x800 0
    thPrio127 #x02000000 0 (:ptr l) #x800 127
    thL #x02000000 0 (:ptr l) #x800 9
    ;; iop_thread_info_t: its current priority at +32
    info 0 0 0 0 0 0 0 0 info-prio 0 0 0 0 0 0 0 0 0
    lid 0 l-prio0 0 l-prio1 0 r-huge 0 r-nofill 0 r-clear 0 r-prio0 0 r-prio127 0
    myid 0 r-del-self 0 r-del-mine 0 mid 0 sid 0 did 0 s-res 0 d-res 0
    r-rw-self 0 r-rw-mine 0 r-rw-none 0 r-rw-dormant 0 r-rw-ready 0 r-irw 0 r-rw-s 0 r-rw-d 0
    logpos 0 logbuf 0 0))

(defun iopth2-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *th2-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testT" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((at (l) (iop-ram (+ base (irx-label labels l)))))
        (check "the module loads" id 1)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 200000)
        (check "create: stack size #xFFFFFFFF -400; TH_NO_FILLSTACK, TH_CLEAR_STACK -401; priority 0, 127 -403"
               (list (at 'r-huge) (at 'r-nofill) (at 'r-clear) (at 'r-prio0) (at 'r-prio127))
               (mapcar (lambda (e) (wrap 32 e)) '(-400 -401 -401 -403 -403)))
        (check "stat: L's current priority 0 before its start, 9 after" (list (at 'l-prio0) (at 'l-prio1)) '(0 9))
        (check "delete: TH_SELF -406, its own id -414"
               (list (at 'r-del-self) (at 'r-del-mine)) (list (wrap 32 -406) (wrap 32 -414)))
        (check "the start returned 0" (aref *iop-mod-start* 0) 0))))
  nil)

(iopth2-main)
