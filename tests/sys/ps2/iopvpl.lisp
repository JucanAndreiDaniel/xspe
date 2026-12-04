;;;; iopvpl.lisp - tests of thvpool, the IOP kernel's variable-size pools over heaplib's heaps, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One IRX made here (irx.lisp) whose start, in modload's thread of
;;;; priority 8:
;;;;  - creates pools as ps2autotests' kernel/iop/vpool/create does, and
;;;;    pAllocates from a pool of #x1000 bytes as vpool/pallocate does, alone
;;;;    and after blocks of #x800, #x400, #x200 and #x100; each result, or
;;;;    the pool's free size before the block is freed again, is kept. The
;;;;    values wanted are the console's, from their .expected files
;;;;    [PS2AUTOTESTS]: a block takes its size rounded up to 8 and 8 more, a
;;;;    pool's size is its heap's free size at its creation, a heap sysmem
;;;;    cannot give leaves a pool whose sizes are -4;
;;;;  - then waits as thvpool.c does [PS2SDK]: thread W (priority 7) asks a
;;;;    pool with #x800 and #x400 bytes taken for #x800 more with AllocateVpl
;;;;    and waits; the start's FreeVpl of the #x800 block gives it to W, which
;;;;    runs at once; W asks again and waits, and DeleteVpl ends its wait
;;;;    with KE_WAIT_DELETE;
;;;;  - takes three blocks and frees them in the order middle, top, bottom:
;;;;    each joins the free memory beside it, and the whole pool can be taken
;;;;    again; a block freed twice, or an address no block starts at: -1.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defun logc (ch) (list (list 'addiu 4 0 (char-code ch)) '(:call logc)))

(defun create (attr option size)
  "CreateVpl of a pool; its id, or its error, then ReferVplStatus's attr, option, waiters, size and free size (all
   0 after an error) kept by REC-POOL, the pool deleted"
  `((:li 8 ,attr) (:store 8 param) (:li 8 ,option) (:store 8 param-option) (:li 8 ,size) (:store 8 param-size)
    (:la 4 param) (:call CreateVpl) (:call rec-pool)))

(defun try (size)
  "pAllocateVpl(pool, SIZE): its error, or the pool's free size with the block, kept by REC-TRY"
  `((:load 4 vid) (:li 5 ,size) (:call pAllocateVpl) (:call rec-try)))

(defparameter *sizes* '(128 129 137 256 2048 4096 32768 -1 -5 -8 -128))

(defparameter *vpl-items*
  `(start
    (addiu 29 29 -32) (sw 31 28 29)
    ;; ---- create
    ,@(create #x200 #x1234 #x2000) ,@(create 2 #x1234 #x2000) ,@(create -1 #x1234 #x2000)
    ,@(create #x200 #x1234 #x20000000) ,@(create #x200 #x1234 -8192) ,@(create -1 #x1234 -8192)
    ;; ---- pallocate: alone, then after four blocks
    (:li 8 0) (:store 8 param) (:store 8 param-option) (:li 8 #x1000) (:store 8 param-size)
    (:la 4 param) (:call CreateVpl) (:store 2 vid)
    ,@(loop for s in *sizes* append (try s))
    (:load 4 vid) (:call DeleteVpl)
    (:la 4 param) (:call CreateVpl) (:store 2 vid)
    ,@(loop for s in '(#x800 #x400 #x200 #x100) append `((:load 4 vid) (:li 5 ,s) (:call pAllocateVpl)))
    ,@(loop for s in *sizes* append (try s))
    (:load 4 vid) (:call DeleteVpl)
    (:li 8 -1) (:store 8 vid) ,@(try 256) ,@(try -128)
    (:load 4 vid) (:la 5 info) (:call iReferVplStatus) (:store 2 r-irefer)
    ;; ---- AllocateVpl's wait
    (:la 4 param) (:call CreateVpl) (:store 2 vid)
    (:load 4 vid) (:li 5 #x800) (:call pAllocateVpl) (:store 2 big)
    (:load 4 vid) (:li 5 #x400) (:call pAllocateVpl)
    (:la 4 thW) (:call CreateThread) (addu 4 2 0) (addiu 5 0 0) (:call StartThread)
    ,@(logc #\a)
    (:load 4 vid) (:la 5 info) (:call ReferVplStatus) (:load 8 info-waiters) (:store 8 waiters)
    (:load 4 vid) (:load 5 big) (:call FreeVpl) (:store 2 r-free)
    ,@(logc #\b)
    (:load 4 vid) (:call DeleteVpl) (:store 2 r-delete)
    ,@(logc #\c)
    ;; ---- frees joined to the free memory beside them, in any order
    (:la 4 param) (:call CreateVpl) (:store 2 vid)
    ,@(loop for b in '(ba bb bc) append `((:load 4 vid) (:li 5 #x100) (:call pAllocateVpl) (:store 2 ,b)))
    (:load 4 vid) (:load 5 bb) (:call FreeVpl) (:store 2 r-free-b)
    (:load 4 vid) (:load 5 bb) (:call FreeVpl) (:store 2 r-free-b2)
    (:load 4 vid) (:load 5 ba) (:call FreeVpl)
    (:load 4 vid) (:load 5 bc) (:call FreeVpl)
    (:load 4 vid) (:li 5 #x10) (:call FreeVpl) (:store 2 r-free-none)
    (:load 4 vid) (:la 5 info) (:call ReferVplStatus) (:load 8 info-free) (:store 8 joined)
    (:load 4 vid) (:li 5 4048) (:call pAllocateVpl) (:store 2 whole)
    (:load 4 vid) (:call DeleteVpl)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 0)
    ;; ---- W: AllocateVpl(#x800), twice, each result kept
    w (addiu 29 29 -24) (sw 31 20 29)
    (:load 4 vid) (:li 5 #x800) (:call AllocateVpl) (:store 2 w-got1) ,@(logc #\W)
    (:load 4 vid) (:li 5 #x800) (:call AllocateVpl) (:store 2 w-got2) ,@(logc #\X)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (sll 0 0 0)
    ;; ---- rec-pool(v0 the id or error), rec-try(v0 the block or error): the next words of OUT
    rec-pool (addiu 29 29 -24) (sw 31 20 29) (sw 2 16 29)
    (:call out) (lw 2 16 29) (sll 0 0 0) (blez 2 rec-pool-err) (sll 0 0 0)
    (lw 4 16 29) (:la 5 info) (:call ReferVplStatus)
    (:load 2 info) (:call out) (:load 2 info-option) (:call out) (:load 2 info-waiters) (:call out)
    (:load 2 info-size) (:call out) (:load 2 info-free) (:call out)
    (lw 4 16 29) (:call DeleteVpl)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (sll 0 0 0)
    rec-pool-err (addiu 2 0 0) (:call out) (:call out) (:call out) (:call out) (:call out)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (sll 0 0 0)
    rec-try (addiu 29 29 -24) (sw 31 20 29) (sw 2 16 29)
    (bltz 2 rec-try-out) (sll 0 0 0)
    (:load 4 vid) (:la 5 info) (:call ReferVplStatus)
    (:load 4 vid) (lw 5 16 29) (:call FreeVpl)
    (:load 2 info-free)
    rec-try-out (:call out)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (sll 0 0 0)
    ;; ---- out(v0): the next word of OUT; logc(a0): the next letter of the log
    out (:load 8 outpos) (:la 9 outbuf) (sll 10 8 2) (addu 9 9 10) (sw 2 0 9) (addiu 8 8 1) (:store 8 outpos)
    (jr 31) (sll 0 0 0)
    logc (:load 8 logpos) (:la 9 logbuf) (addu 9 9 8) (sb 4 0 9) (addiu 8 8 1) (:store 8 logpos) (jr 31) (sll 0 0 0)
    (:import "thvpool" #x0101 (4 CreateVpl) (5 DeleteVpl) (6 AllocateVpl) (7 pAllocateVpl) (9 FreeVpl)
             (11 ReferVplStatus) (12 iReferVplStatus))
    (:import "thbase" #x0101 (4 CreateThread) (6 StartThread))
    ;; iop_vpl_param: attr, option, size; iop_vpl_info_t: attr, option, size, free size, waiters, 3 more
    param 0 param-option 0 param-size 0
    info 0 info-option 0 info-size 0 info-free 0 info-waiters 0 0 0 0
    thW #x02000000 0 (:ptr w) #x800 7
    vid 0 big 0 waiters 0 r-free 0 r-delete 0 r-irefer 0 w-got1 0 w-got2 0
    ba 0 bb 0 bc 0 r-free-b 0 r-free-b2 0 r-free-none 0 joined 0 whole 0
    logpos 0 logbuf 0 0
    outpos 0 outbuf ,@(make-list 72 :initial-element 0)))

(defun iopvpl-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *vpl-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testV" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((at (l) (iop-ram (+ base (irx-label labels l))))
             (out (from n) (loop for i from from below (+ from n)
                                 collect (let ((w (iop-ram (+ base (irx-label labels 'outbuf) (* 4 i)))))
                                           (if (logbitp 31 w) (- w #x100000000) w))))
             (text-at (l n) (coerce (loop for i below n
                                          collect (code-char (ram-read8 (+ +iop-flat+ base (irx-label labels l) i))))
                                    'string)))
        (check "the module loads" id 1)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 400000)
        (check "the words kept" (at 'outpos) 60)
        (check "create: #x200 #x1234 #x2000: attr 200, option 1234, no waiters, size and free size 8152"
               (cdr (out 0 6)) '(#x200 #x1234 0 8152 8152))
        (check "attributes 2 and ~0: -401" (list (car (out 6 1)) (car (out 12 1))) '(-401 -401))
        (check "sizes #x20000000 and -#x2000: a pool, its sizes -4"
               (list (cdr (out 18 6)) (cdr (out 24 6))) '((#x200 #x1234 0 -4 -4) (#x200 #x1234 0 -4 -4)))
        (check "attribute ~0 and size -#x2000: -401" (car (out 30 1)) -401)
        (check "pallocate alone: 128 129 137 256 2048 4096 32768 -1 -5 -8 -128"
               (out 36 11) '(3920 3912 3904 3792 2000 -427 -427 4048 4048 -400 -400))
        (check "pallocate after #x800, #x400, #x200, #x100"
               (out 47 11) '(48 40 32 -400 -400 -427 -427 176 176 -400 -400))
        (check "no pool ~0: -411, -411; iReferVplStatus from a thread: -100"
               (append (out 58 2) (list (sext 32 (at 'r-irefer)))) '(-411 -411 -100))
        (check "AllocateVpl waits (one waiter); FreeVpl gives W the block, W runs at once; DeleteVpl ends W's second wait"
               (list (text-at 'logbuf (at 'logpos)) (at 'waiters) (at 'r-free) (at 'r-delete)
                     (= (at 'w-got1) (at 'big)) (sext 32 (at 'w-got2)))
               '("aWbXc" 1 0 0 t -425))
        (check "blocks from the top down, 264 bytes apart (#x100 and 8)"
               (list (- (at 'ba) (at 'bb)) (- (at 'bb) (at 'bc))) '(264 264))
        (check "the middle block freed: 0; again, and an address no block starts at: -1"
               (list (at 'r-free-b) (sext 32 (at 'r-free-b2)) (sext 32 (at 'r-free-none))) '(0 -1 -1))
        (check "the three freed in the order middle, top, bottom: the pool whole again, 4056 free, 4048 bytes taken"
               (list (at 'joined) (< 0 (at 'whole) (at 'bc))) '(4056 t))
        (check "the start returned 0" (aref *iop-mod-start* 0) 0))))
  nil)

(iopvpl-main)
