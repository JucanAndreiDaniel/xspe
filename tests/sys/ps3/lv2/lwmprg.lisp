;; a PPU program on one lwmutex, after casprg.lisp (schedprg.lisp's helpers):
;; the main thread starts three workers, and each of the four threads does N
;; rounds. A round adds 1 to one word four times with a plain load and
;; store, each under the lwmutex: locked twice (it is recursive) and
;; unlocked twice; taken by a trylock tried, with a yield after each
;; refusal, until it succeeds; locked with a
;; timeout of 50 microseconds, asked again when it runs out; and, still
;; under that lock, after a wait of 20 microseconds on a lwcond, which gives
;; the lwmutex up and takes it back when the wait ends. A worker then counts
;; itself done under the lwmutex and signals every waiter of the lwcond; main
;; waits on it for the three, joins them and destroys both. The word must be
;; 16N: no add is lost only if the lwmutex excludes. On host threads in a
;; build that weakens the machine lock (the weak-locks switch) the
;; uncontended locks and unlocks run without it, beside the sleeps,
;; hand-overs, timeouts and the lwcond's requeues that hold it.
(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun lwm-rounds (who)
    "the rounds of a thread, r28 of them; WHO names its labels"
    (flet ((label (name) (intern (format nil "~A-~A" who name) :sys.ps3.lv2))
           (add () '((lwz 5 #x250 30) (addi 5 5 1) (stw 5 #x250 30)))
           (unlock () `((addi 3 30 #x200) ,@(hcall "sys_lwmutex_unlock"))))
      `(,(label "ROUND")
        (addi 3 30 #x200) (li 4 0) ,@(hcall "sys_lwmutex_lock")
        (addi 3 30 #x200) (li 4 0) ,@(hcall "sys_lwmutex_lock")
        ,@(add) ,@(unlock) ,@(unlock)
        (b ,(label "TRY"))
        ,(label "BUSY")
        ,@(syscall 43)                                      ; sys_ppu_thread_yield, then again
        ,(label "TRY")
        (addi 3 30 #x200) ,@(hcall "sys_lwmutex_trylock") (cmpwi 3 0) (bne ,(label "BUSY"))
        ,@(add) ,@(unlock)
        ,(label "TIMED")
        (addi 3 30 #x200) (li 4 50) ,@(hcall "sys_lwmutex_lock") (cmpwi 3 0) (bne ,(label "TIMED"))
        ,@(add)
        (addi 3 30 #x220) (li 4 20) ,@(hcall "sys_lwcond_wait")
        ,@(add) ,@(unlock)
        (addi 28 28 -1) (cmpwi 28 0) (bne ,(label "ROUND")))))

  (defparameter *lwm-asm*
    `(main-l
      (lis 30 4)
      (addi 3 30 #x200) (addi 4 30 #x230) ,@(hcall "sys_lwmutex_create")
      (addi 3 30 #x220) (addi 4 30 #x200) (addi 5 30 #x240) ,@(hcall "sys_lwcond_create")
      (addi 3 30 #x260) (addi 4 30 #x278) (li 5 0) (li 6 500) (lis 7 1) (li 8 1) (addi 9 30 #x90)
      ,@(hcall "sys_ppu_thread_create")
      (addi 3 30 #x268) (addi 4 30 #x278) (li 5 0) (li 6 500) (lis 7 1) (li 8 1) (addi 9 30 #x90)
      ,@(hcall "sys_ppu_thread_create")
      (addi 3 30 #x270) (addi 4 30 #x278) (li 5 0) (li 6 500) (lis 7 1) (li 8 1) (addi 9 30 #x90)
      ,@(hcall "sys_ppu_thread_create")
      (lwz 28 #x254 30)
      ,@(lwm-rounds "MAIN")
      (addi 3 30 #x200) (li 4 0) ,@(hcall "sys_lwmutex_lock")
      l-wait
      (lwz 5 #x258 30) (cmpwi 5 3) (beq l-done)
      (addi 3 30 #x220) (li 4 0) ,@(hcall "sys_lwcond_wait")
      (b l-wait)
      l-done
      (addi 3 30 #x200) ,@(hcall "sys_lwmutex_unlock")
      (ld 3 #x260 30) (addi 4 30 #x288) ,@(syscall 44)
      (ld 3 #x268 30) (addi 4 30 #x288) ,@(syscall 44)
      (ld 3 #x270 30) (addi 4 30 #x288) ,@(syscall 44)
      (addi 3 30 #x220) ,@(hcall "sys_lwcond_destroy") (stw 3 #x290 30)
      (addi 3 30 #x200) ,@(hcall "sys_lwmutex_destroy") (stw 3 #x294 30)
      (li 3 0) ,@(syscall 41)

      worker-l
      (mflr 31) (lis 30 4) (lwz 28 #x254 30)
      ,@(lwm-rounds "WORKER")
      (addi 3 30 #x200) (li 4 0) ,@(hcall "sys_lwmutex_lock")
      (lwz 5 #x258 30) (addi 5 5 1) (stw 5 #x258 30)
      (addi 3 30 #x220) ,@(hcall "sys_lwcond_signal_all")
      (addi 3 30 #x200) ,@(hcall "sys_lwmutex_unlock")
      (li 3 0) (mtlr 31) (blr))))

(defconstant lwm-org #x24000)

(defmacro define-lwm-program (name)
  `(define-words ,name ,(ppu-assemble *lwm-asm* lwm-org)))

(define-lwm-program *lwm-prog*)

(defmacro lwm-label (label) (asm-label *lwm-asm* label lwm-org))

(defun run-program-l (cpu n max)
  "boot program L as the process, N rounds a thread, run it for at most MAX
   instructions -> the word"
  (declare (type ppu cpu) (type (unsigned-byte 32) n) (type (unsigned-byte 64) max))
  (sched-program cpu (lwm-label main-l))
  (dotimes (i (length *lwm-prog*))
    (mem-write 32 (+ lwm-org (* 4 i)) (aref *lwm-prog* i)))
  (mem-write 32 (+ prog-data #x230) sys_sync_priority)
  (mem-write 32 (+ prog-data #x234) sys_sync_recursive)
  (mem-write 32 (+ prog-data #x278) (lwm-label worker-l))
  (mem-write 32 (+ prog-data #x250) 0)
  (mem-write 32 (+ prog-data #x254) n)
  (mem-write 32 (+ prog-data #x258) 0)
  (sched-run cpu max)
  (mem-read 32 (+ prog-data #x250)))

(defun show-program-l ()
  "what program L left: the workers done, the destroys' results, the dead lwmutex's owner and waiter"
  (show-word "workers done" (mem-read 32 (+ prog-data #x258)))
  (show-word "lwcond destroy" (mem-read 32 (+ prog-data #x290)))
  (show-word "lwmutex destroy" (mem-read 32 (+ prog-data #x294)))
  (show-word "owner" (mem-read 32 (+ prog-data #x200)))
  (show-word "waiter" (mem-read 32 (+ prog-data #x204))))

(defun lwm-weak-calls ()
  "the calls done without the machine lock since the reset (dispatch.lisp)"
  (let ((n 0))
    (declare (type (unsigned-byte 64) n))
    (dotimes (i (length *hle-weak-calls*) n)
      (setq n (wrap 64 (+ n (- (aref *hle-weak-calls* i) (aref *hle-weak-locked* i))))))))
