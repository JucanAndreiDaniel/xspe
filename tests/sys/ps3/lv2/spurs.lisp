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
