;; cellSpurs: an instance, a taskset, tasks (small SPU ELFs assembled here)
;; run by the SPU pool, the taskset's system calls (exit, wait for a
;; signal), signals from the PPU, SPU events to an LV2 queue, an event flag
;; a PPU thread waits on, and the PPU push of an ANY2ANY LF queue waking
;; the task registered as its waiter.

(in-package :sys.ps3.lv2)

(hle-reset)
(defparameter *m* #x00200000)
(defparameter *spurs* (+ *m* #x1000))
(defparameter *taskset* (+ *m* #x3000))
(defparameter *res* (+ *m* #xC000))       ; what the tasks write back, 0x40 apart

;;; SPU code of the tasks

(defun spu-syscall (n)
  "call the taskset's system call N: its address is the word at 0xC4 of the
   policy module context whose address is at LS 0x2FB8"
  `((lqa 70 #x2FB0) (rotqbyi 70 70 8) (lqd 71 #xC0 70) (rotqbyi 71 71 4) (il 3 ,n) (bisl 0 71)))

(defun spu-exit (code)
  "the task's exit code at LS 0x2FD0, then the EXIT call"
  `((il 72 ,code) (ila 73 #x2FD0) (lqa 74 #x2FD0) (cwd 75 0 73) (shufb 74 72 74 75) (stqa 74 #x2FD0)
    ,@(spu-syscall 0)))

(defun spu-dma (cmd reg ea-reg)
  "16 bytes between LS 0x1000 and the EA in EA-REG (CMD 0x20 put, 0x40 get), tag 1; a put sends REG"
  `(,@(if (= cmd #x20) `((stqa ,reg #x1000)) nil)
    (ila 60 #x1000) (wrch 16 60) (il 61 0) (wrch 17 61) (wrch 18 ,ea-reg) (il 62 16) (wrch 19 62)
    (il 63 1) (wrch 20 63) (il 64 ,cmd) (wrch 21 64) (il 65 2) (wrch 22 65) (il 66 2) (wrch 23 66) (rdch 67 24)
    ,@(if (= cmd #x40) `((lqa ,reg #x1000)) nil)))

(defun spu-sym (x)
  "X, a mnemonic or a label written in this package, as the SPU assembler's symbol"
  (if (and (symbolp x) x (not (keywordp x))) (intern (symbol-name x) :isa.spu) x))

(defun put-spu-elf (ea program)
  "a big-endian SPU executable at EA: PROGRAM loaded and entered at LS 0x3000"
  (let ((words (isa.spu:spu-assemble (mapcar (lambda (x) (if (consp x) (mapcar #'spu-sym x) (spu-sym x))) program)
                                     :origin #x3000)))
    (dotimes (i #x80) (mem-write 8 (+ ea i) 0))
    (mem-write 32 ea #x7F454C46)
    (mem-write 8 (+ ea 4) 1) (mem-write 8 (+ ea 5) 2) (mem-write 8 (+ ea 6) 1)
    (mem-write 16 (+ ea 16) 2) (mem-write 16 (+ ea 18) #x17)          ; ET_EXEC, EM_SPU
    (mem-write 32 (+ ea 24) #x3000) (mem-write 32 (+ ea 28) 52)       ; entry, program headers
    (mem-write 16 (+ ea 42) 32) (mem-write 16 (+ ea 44) 1)
    (mem-write 32 (+ ea 52) 1) (mem-write 32 (+ ea 56) #x80)          ; PT_LOAD from file offset 0x80
    (mem-write 32 (+ ea 60) #x3000) (mem-write 32 (+ ea 64) #x3000)
    (mem-write 32 (+ ea 68) (* 4 (length words))) (mem-write 32 (+ ea 72) (* 4 (length words)))
    (mem-write 32 (+ ea 76) 5)
    (loop for w in words for a from (+ ea #x80) by 4 do (mem-write 32 a w))
    ea))

;; A: writes argument word 0 + 1 and r4 (taskset argument, instance) to argument word 1, exits with 7
(put-spu-elf (+ *m* #x8000)
             `((ai 5 3 1) (rotqbyi 6 3 4) ,@(spu-dma #x20 5 6) (ai 6 6 16) ,@(spu-dma #x20 4 6) ,@(spu-exit 7)))
;; B: waits for a signal, then writes argument word 0 + 100 to argument word 1
(put-spu-elf (+ *m* #x8400)
             `((ori 20 3 0) ,@(spu-syscall 2) (ai 5 20 100) (rotqbyi 6 20 4) ,@(spu-dma #x20 5 6) ,@(spu-exit 0)))
;; C: waits for a signal, then copies 16 bytes from argument word 2 to argument word 1
(put-spu-elf (+ *m* #x8800)
             `((ori 20 3 0) ,@(spu-syscall 2) (rotqbyi 6 20 8) ,@(spu-dma #x40 5 6)
               (rotqbyi 6 20 4) ,@(spu-dma #x20 5 6) ,@(spu-exit 0)))
;; E: sends an event through SPU port (argument word 0) with data 0x42 and argument word 1,
;; then writes the result it reads back to argument word 2
(put-spu-elf (+ *m* #x8C00)
             `((rotqbyi 6 3 4) (wrch 28 6) (shli 7 3 24) (iohl 7 #x42) (wrch 30 7) (rdch 8 29)
               (rotqbyi 6 3 8) ,@(spu-dma #x20 8 6) ,@(spu-exit 0)))

(defun task-arg (n w0 w1 &optional (w2 0))
  (let ((a (+ *m* #xF000 (* 16 n))))
    (mem-write 32 a w0) (mem-write 32 (+ a 4) w1) (mem-write 32 (+ a 8) w2) (mem-write 32 (+ a 12) 0)
    a))

(defun task-state (id &optional (taskset *taskset*))
  "the HLE's state of task ID of TASKSET, TK-FREE once it has exited"
  (let ((tk (spurs-tk-find (spurs-ts-find taskset) id))) (if (= tk spurs-tk-max) tk-free (aref *tk-state* tk))))
(defun run-spus () (dotimes (i 20) (spu-tick 100000)))

(let* ((cpu (make-cpu)) (sp (hle-module "cellSpurs")) (id (+ *m* #x10)))
  ;;; the instance and the taskset
  (call cpu sp (nid "cellSpursInitialize") 0 2 100 2 0)
  (check "instance at 0" (r3 cpu) cell_spurs_core_error_null_pointer)
  (call cpu sp (nid "cellSpursInitialize") (+ *spurs* 8) 2 100 2 0)
  (check "instance not aligned" (r3 cpu) cell_spurs_core_error_align)
  (call cpu sp (nid "cellSpursInitialize") *spurs* 2 100 2 0)
  (check "instance" (r3 cpu) cell_ok)
  (call cpu sp (nid "cellSpursInitialize") *spurs* 2 100 2 0)
  (check "instance twice" (r3 cpu) cell_spurs_core_error_stat)
  (call cpu sp (nid "cellSpursCreateTaskset") *spurs* *taskset* #x1122334455667788 0 1)
  (check "taskset" (list (r3 cpu) (hexs (mem-read 32 (+ *taskset* ts-wid))) (hexs (mem-read 32 (+ *taskset* #x64))))
         (list cell_ok "00000000" (hexs *spurs*)))

  ;;; a task runs and exits
  (call cpu sp (nid "cellSpursCreateTask") *taskset* id (+ *m* #x8000) 0 0 0 (task-arg 0 41 *res*))
  (let ((a (mem-read 32 id)))
    (check "task A created, enabled and ready" (list (r3 cpu) a (ts-bit *taskset* ts-enabled a))
           (list cell_ok 0 t))
    (run-spus)
    (check "task A wrote argument + 1, the taskset argument and the instance"
           (list (mem-read 32 *res*) (hexs (mem-read 32 (+ *res* 16))) (hexs (mem-read 32 (+ *res* 20)))
                 (hexs (mem-read 32 (+ *res* 28))))
           (list 42 "11223344" "55667788" (hexs *spurs*)))
    (check "task A exited, its bits clear" (list (task-state a) (ts-bit *taskset* ts-enabled a)
                                                 (ts-bit *taskset* ts-running a))
           (list tk-free nil nil)))
  (call cpu sp (nid "cellSpursCreateTask") *taskset* id (+ *m* #x8001) 0 0 0 0)
  (check "task ELF not aligned" (r3 cpu) cell_spurs_task_error_align)

  ;;; WAIT_SIGNAL and the PPU's signal
  (call cpu sp (nid "cellSpursCreateTask") *taskset* id (+ *m* #x8400) 0 0 0 (task-arg 1 5 (+ *res* #x40)))
  (let ((b (mem-read 32 id)))
    (run-spus)
    (check "task B waits for its signal" (list (task-state b) (ts-bit *taskset* ts-waiting b) (mem-read 32 (+ *res* #x40)))
           (list tk-waiting t 0))
    (call cpu sp (nid "_cellSpursSendSignal") *taskset* 99)
    (check "signal to no task" (r3 cpu) cell_spurs_task_error_srch)
    (call cpu sp (nid "_cellSpursSendSignal") *taskset* b)
    (check "signal" (r3 cpu) cell_ok)
    (run-spus)
    (check "task B went on and exited" (list (mem-read 32 (+ *res* #x40)) (task-state b)) (list 105 tk-free)))

  ;;; SPU events: send_event through an SPU port of the instance
  (let* ((qid (+ *m* #x20)) (attr (+ *m* #x40)) (port (+ *m* #x30)) (rq (+ *m* #x60)))
    (guest-set sys-event-queue-attribute protocol attr sys_sync_priority)
    (guest-set sys-event-queue-attribute type attr sys_ppu_queue)
    (sc cpu 128 qid attr 0 8)
    (mem-write 8 port 5)
    (call cpu sp (nid "cellSpursAttachLv2EventQueue") *spurs* (mem-read 32 qid) port 0)
    (check "queue on SPU port 5" (list (r3 cpu) (mem-read 8 port)) (list cell_ok 5))
    (call cpu sp (nid "cellSpursAttachLv2EventQueue") *spurs* (mem-read 32 qid) port 0)
    (check "port 5 taken" (r3 cpu) cell_spurs_core_error_busy)
    (call cpu sp (nid "cellSpursCreateTask") *taskset* id (+ *m* #x8C00) 0 0 0 (task-arg 2 5 #x1234 (+ *res* #x80)))
    (run-spus)
    (sc cpu 131 (mem-read 32 qid) rq 4 (+ rq #x80))
    (check "one event: source, port and data, data 2; the task read CELL_OK"
           (list (r3 cpu) (mem-read 32 (+ rq #x80)) (format nil "~16,'0X" (mem-read 64 rq))
                 (format nil "~16,'0X" (mem-read 64 (+ rq 8))) (mem-read 64 (+ rq 16)) (mem-read 32 (+ *res* #x80)))
           (list cell_ok 1 "FFFFFFFF53505501" "0000000500000042" #x1234 cell_ok))
    (call cpu sp (nid "cellSpursDetachLv2EventQueue") *spurs* 5)
    (check "detach port 5" (r3 cpu) cell_ok)
    (call cpu sp (nid "cellSpursDetachLv2EventQueue") *spurs* 5)
    (check "port 5 free" (r3 cpu) cell_spurs_core_error_srch))

  ;;; join: every task has exited
  (call cpu sp (nid "cellSpursJoinTaskset") *taskset*)
  (check "join" (r3 cpu) cell_ok)
  (call cpu sp (nid "cellSpursJoinTaskset") *taskset*)
  (check "joined taskset is gone" (r3 cpu) cell_spurs_task_error_srch))

;;; an ANY2ANY LF queue: the PPU's push, and the waiter a push signals
(defparameter *ts2* (+ *m* #x5000))
(let* ((cpu (make-cpu)) (sp (hle-module "cellSpurs")) (id (+ *m* #x10))
       (q (+ *m* #xD000)) (buf (+ *m* #xD080)) (src (+ *m* #xD100)) (q1 (+ *m* #xD200)))
  (call cpu sp (nid "cellSpursCreateTaskset") *spurs* *ts2* 0 0 1)
  (check "second taskset, workload 1" (list (r3 cpu) (mem-read 32 (+ *ts2* ts-wid))) (list cell_ok 1))
  (call cpu sp (nid "_cellSpursLFQueueInitialize") (logior *spurs* 1) q buf 16 2 3)
  (check "queue: ANY2ANY, 2 entries of 16 bytes"
         (list (r3 cpu) (hexs (mem-read 32 (+ q #x1C))) (mem-read 32 (+ q #x24)) (hexs (mem-read 16 (+ q #x30))))
         (list cell_ok (hexs (logior buf 1)) 3 "0000FFFF"))
  (call cpu sp (nid "cellSpursLFQueueAttachLv2EventQueue") q)
  (check "attach" (r3 cpu) cell_ok)
  (dotimes (i 16) (mem-write 8 (+ src i) (+ #xA0 i)))
  (call cpu sp (nid "_cellSpursLFQueuePushBody") 0 src 0)
  (check "push to no queue" (r3 cpu) cell_sync_error_null_pointer)
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q (+ src 8) 0)
  (check "push from a buffer not aligned" (r3 cpu) cell_sync_error_align)
  ;; task C waits; the queue holds it as libsync's pop registers a waiter:
  ;; one registered, its id (workload << 8 | task) in slot 0
  (call cpu sp (nid "cellSpursCreateTask") *ts2* id (+ *m* #x8800) 0 0 0 (task-arg 3 0 (+ *res* #xC0) buf))
  (let ((c (mem-read 32 id)))
    (run-spus)
    (check "task C waits" (task-state c *ts2*) tk-waiting)
    (mem-write 16 (+ q 4) 1) (mem-write 16 (+ q #x32) (logior #x100 c))
    (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
    (check "push 1: entry 0, both push pointers 1, the waiter signalled (signalled 1)"
           (list (r3 cpu) (hexs (mem-read 32 buf)) (mem-read 16 (+ q #xE)) (mem-read 16 (+ q 8))
                 (hexs (mem-read 16 (+ q 4))) (task-state c *ts2*))
           (list cell_ok "A0A1A2A3" 1 1 "00000401" tk-running))
    (run-spus)
    (check "task C read entry 0" (hexs (mem-read 32 (+ *res* #xC0))) "A0A1A2A3"))
  ;; 30 registrations later the count is back at 0: the waiter is in slot 29 mod 15
  (call cpu sp (nid "cellSpursCreateTask") *ts2* id (+ *m* #x8800) 0 0 0 (task-arg 4 0 (+ *res* #x100) (+ buf 16)))
  (let ((d (mem-read 32 id)))
    (run-spus)
    (mem-write 16 (+ q 4) (logior (ash 29 10) (ash 29 5))) (mem-write 16 (+ q #x32 28) (logior #x100 d))
    (dotimes (i 16) (mem-write 8 (+ src i) (+ #xB0 i)))
    (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
    (check "push 2: entry 1, the waiter of slot 14 signalled, signalled 29 -> 0"
           (list (r3 cpu) (hexs (mem-read 32 (+ buf 16))) (mem-read 16 (+ q #xE)) (hexs (mem-read 16 (+ q 4)))
                 (task-state d *ts2*))
           (list cell_ok "B0B1B2B3" 2 "000003A0" tk-running))
    (run-spus)
    (check "task D read entry 1" (hexs (mem-read 32 (+ *res* #x100))) "B0B1B2B3"))
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
  (check "full: AGAIN, nothing written" (list (r3 cpu) (mem-read 16 (+ q #xE))) (list cell_sync_error_again 2))
  ;; blocking: the thread gives its slice up to call again, r3 (the queue) left alone
  (setq *sched-switch* 0)
  (setf (ppu-pc cpu) #x10000)
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 1)
  (check "full, blocking: the call retries" (list (r3 cpu) (ppu-npc cpu) *sched-switch* (mem-read 16 (+ q #xE)))
         (list q #x10000 1 2))
  (setq *sched-switch* 0)
  ;; the SPU side popped both: pop pointer and pops completed at 2
  (mem-write 16 (+ q 6) 2) (mem-write 16 q 2)
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
  (check "pointer 2 is entry 0; no waiter left to signal" (list (r3 cpu) (mem-read 16 (+ q #xE)) (hexs (mem-read 16 (+ q 4))))
         (list cell_ok 3 "000003A0"))
  (mem-write 16 (+ q 8) 2)
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
  (check "another push still open: AGAIN" (r3 cpu) cell_sync_error_again)
  (mem-write 16 (+ q 8) 3)
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
  (check "pointer 3 is entry 1, then both wrap to 0" (list (r3 cpu) (mem-read 16 (+ q #xE)) (mem-read 16 (+ q 8)))
         (list cell_ok 0 0))
  (call cpu sp (nid "_cellSpursLFQueueInitialize") (logior *spurs* 1) (+ q1 8) buf 16 2 1)
  (check "queue not aligned: the SPURS task error" (r3 cpu) cell_spurs_task_error_align)
  (call cpu sp (nid "_cellSpursLFQueueInitialize") (logior *spurs* 1) q1 buf 16 2 1)
  (call cpu sp (nid "_cellSpursLFQueueInitialize") (logior *spurs* 1) q1 buf 16 2 1)
  (check "a queue initialized again: its memory is not zero" (r3 cpu) (logior #x80410900 (logand cell_sync_error_stat #xFF)))
  (call cpu sp (nid "_cellSpursLFQueuePushBody") q1 src 0)
  (check "the PPU pushes to no SPU2PPU queue" (list (r3 cpu) (mem-read 16 (+ q1 #xE))) (list cell_sync_error_perm 0))
  (call cpu sp (nid "cellSpursJoinTaskset") *ts2*)
  (check "join the second taskset" (r3 cpu) cell_ok))

;;; an event flag (SPU to PPU) a PPU thread waits on
(defparameter *ts3* (+ *m* #x1A000))       ; a taskset is 0x1900 bytes: clear of the ELFs at 0x8000
(let* ((cpu (make-cpu)) (sp (hle-module "cellSpurs")) (id (+ *m* #x10)) (ef (+ *m* #xE000)) (mask (+ *m* #x70)))
  (call cpu sp (nid "cellSpursCreateTaskset") *spurs* *ts3* 0 0 1)
  (call cpu sp (nid "_cellSpursEventFlagInitialize") 0 *ts3* ef 0 ef-spu2ppu)
  (check "flag, clear mode auto" (list (r3 cpu) (mem-read 8 (+ ef ef-direction)) (hexs (mem-read 8 (+ ef ef-spu-port))))
         (list cell_ok 1 "000000FF"))
  (mem-write 16 mask 1)
  (call cpu sp (nid "cellSpursEventFlagWait") ef mask 0)
  (check "wait before the attach" (r3 cpu) cell_spurs_task_error_stat)
  (call cpu sp (nid "cellSpursEventFlagAttachLv2EventQueue") ef)
  (let ((port (mem-read 8 (+ ef ef-spu-port))))
    (check "attach: a queue on the first dynamic port"
           (list (r3 cpu) port (/= (mem-read 32 (+ ef ef-event-queue-id)) 0)) (list cell_ok 16 t))
    (mem-write 16 (+ ef ef-events) 3)
    (call cpu sp (nid "cellSpursEventFlagWait") ef mask 0)
    (check "met at once (OR): mask 1, bit 0 cleared" (list (r3 cpu) (mem-read 16 mask) (mem-read 16 (+ ef ef-events)))
           (list cell_ok 1 2))
    (mem-write 16 mask 4)
    (setq *sched-switch* 0)
    (setf (ppu-pc cpu) #x10000)
    (call cpu sp (nid "cellSpursEventFlagWait") ef mask 0)
    (check "not met: the thread waits to call again, its mask in the flag"
           (list (r3 cpu) (ppu-npc cpu) *sched-switch* (mem-read 16 (+ ef ef-ppu-wait-mask)))
           (list ef #x10000 1 4))
    (setq *sched-switch* 0)
    ;; what the SPU side's set writes for the waiter, then its event through the flag's port (task E)
    (mem-write 16 (+ ef ef-events) 6) (mem-write 16 (+ ef ef-ppu-wait-mask) 0)
    (mem-write 8 (+ ef ef-ppu-pending-recv) 1) (mem-write 16 (+ ef ef-pending-recv-task-events) 4)
    (call cpu sp (nid "cellSpursCreateTask") *ts3* id (+ *m* #x8C00) 0 0 0 (task-arg 5 port 0 (+ *res* #x140)))
    (run-spus)
    (call cpu sp (nid "cellSpursEventFlagWait") ef mask 0)
    (check "the event ends the wait: mask 4, nothing pending; the task's send got CELL_OK"
           (list (r3 cpu) (mem-read 16 mask) (mem-read 8 (+ ef ef-ppu-pending-recv)) (mem-read 32 (+ *res* #x140)))
           (list cell_ok 4 0 cell_ok))
    (call cpu sp (nid "cellSpursEventFlagClear") ef 2)
    (check "clear bit 1" (list (r3 cpu) (mem-read 16 (+ ef ef-events))) (list cell_ok 4))
    (call cpu sp (nid "cellSpursEventFlagDetachLv2EventQueue") ef)
    (check "detach" (list (r3 cpu) (hexs (mem-read 8 (+ ef ef-spu-port)))) (list cell_ok "000000FF"))))

;;; version 1 queues: the PPU's push to a PPU2SPU LF queue, its pop from an
;;; SPU2PPU SPURS queue, each signalling the other side's next waiter
(defparameter *ts4* (+ *m* #x12000))
(let* ((cpu (make-cpu)) (sp (hle-module "cellSpurs")) (id (+ *m* #x10))
       (q (+ *m* #x14000)) (buf (+ *m* #x14080)) (src (+ *m* #x14100)) (dst (+ *m* #x14180))
       (sq (+ *m* #x14200)) (sbuf (+ *m* #x14280)))
  (call cpu sp (nid "cellSpursCreateTaskset") *spurs* *ts4* 0 0 1)
  (let ((wid (mem-read 32 (+ *ts4* ts-wid))))
    (call cpu sp (nid "_cellSpursLFQueueInitialize") *ts4* q buf 16 2 lfq-ppu2spu)
    (check "PPU2SPU queue" (list (r3 cpu) (hexs (mem-read 32 (+ q #x20)))) (list cell_ok "FFFFFFFF"))
    ;; task F waits, registered as libsync's version 1 pop registers: push2's count 1, its id in slot 0
    (call cpu sp (nid "cellSpursCreateTask") *ts4* id (+ *m* #x8800) 0 0 0 (task-arg 6 0 (+ *res* #x180) buf))
    (let ((f (mem-read 32 id)))
      (run-spus)
      (mem-write 16 (+ q #x30) 1) (mem-write 16 (+ q #x32) (logior (ash wid 8) f))
      (dotimes (i 16) (mem-write 8 (+ src i) (+ #xC0 i)))
      (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
      (check "push: entry 0, push pointer and pushes completed 1, the popper signalled"
             (list (r3 cpu) (hexs (mem-read 32 buf)) (mem-read 16 (+ q #xE)) (mem-read 16 (+ q 8))
                   (hexs (mem-read 16 (+ q #x30))) (task-state f *ts4*))
             (list cell_ok "C0C1C2C3" 1 1 "00000401" tk-running))
      (run-spus)
      (check "task F read entry 0" (hexs (mem-read 32 (+ *res* #x180))) "C0C1C2C3"))
    (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
    (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
    (check "full after 2: AGAIN" (list (r3 cpu) (mem-read 16 (+ q #xE))) (list cell_sync_error_again 2))
    ;; the SPU side popped one: pop pointer and pops completed 1
    (mem-write 16 (+ q 6) 1) (mem-write 16 q 1)
    (call cpu sp (nid "_cellSpursLFQueuePushBody") q src 0)
    (check "pointer 2 is entry 0 again" (list (r3 cpu) (mem-read 16 (+ q #xE)) (mem-read 16 (+ q 8))) (list cell_ok 3 3))
    (call cpu sp (nid "_cellSpursQueueInitialize") 0 *ts4* sq sbuf 16 2 lfq-spu2ppu)
    (check "SPU2PPU SPURS queue" (r3 cpu) cell_ok)
    (call cpu sp (nid "cellSpursQueuePopBody") sq dst 0 0)
    (check "empty: AGAIN, as the SPURS task error" (r3 cpu) cell_spurs_task_error_again)
    (setq *sched-switch* 0)
    (setf (ppu-pc cpu) #x10000)
    (call cpu sp (nid "cellSpursQueuePopBody") sq dst 0 1)
    (check "empty, blocking: the call retries" (list (r3 cpu) (ppu-npc cpu) *sched-switch*) (list sq #x10000 1))
    (setq *sched-switch* 0)
    ;; the SPU side pushed one: entry 0, push pointer and pushes completed 1
    (dotimes (i 16) (mem-write 8 (+ sbuf i) (+ #xD0 i)))
    (mem-write 16 (+ sq #xE) 1) (mem-write 16 (+ sq 8) 1)
    (call cpu sp (nid "cellSpursQueuePopBody") sq dst 1 0)
    (check "peek: the entry, nothing moves" (list (r3 cpu) (hexs (mem-read 32 dst)) (mem-read 16 (+ sq 6)) (mem-read 16 sq))
           (list cell_ok "D0D1D2D3" 0 0))
    (mem-write 32 dst 0)
    ;; task G waits as a pusher of a full queue: pop2's count 1, its id in slot 0
    (call cpu sp (nid "cellSpursCreateTask") *ts4* id (+ *m* #x8800) 0 0 0 (task-arg 7 0 (+ *res* #x1C0) sbuf))
    (let ((g (mem-read 32 id)))
      (run-spus)
      (mem-write 16 (+ sq #x50) 1) (mem-write 16 (+ sq #x52) (logior (ash wid 8) g))
      (call cpu sp (nid "cellSpursQueuePopBody") sq dst 0 0)
      (check "pop: entry 0, pop pointer and pops completed 1, the pusher signalled"
             (list (r3 cpu) (hexs (mem-read 32 dst)) (mem-read 16 (+ sq 6)) (mem-read 16 sq)
                   (hexs (mem-read 16 (+ sq #x50))) (task-state g *ts4*))
             (list cell_ok "D0D1D2D3" 1 1 "00000401" tk-running))
      (run-spus))
    (call cpu sp (nid "cellSpursQueuePushBody") sq src 0)
    (check "the PPU pushes to no SPU2PPU queue" (r3 cpu) (logior #x80410900 (logand cell_sync_error_perm #xFF)))
    (call cpu sp (nid "cellSpursJoinTaskset") *ts4*)
    (check "join the fourth taskset" (r3 cpu) cell_ok)))

