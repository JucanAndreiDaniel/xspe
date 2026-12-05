;; cellSpurs workloads with a policy module of the game (spurswkl.lisp): the
;; attribute, the workload table in the CellSpurs, the kernel giving the
;; instance's SPUs to a ready workload (ready count, idle SPU request,
;; priorities, the workload flag), a policy module's poll and its exit, a
;; shutdown while it runs, and the ids shared with tasksets.
;;
;; The policy module W, assembled here for LS 0xA00, does what a game's does
;; through the kernel's context: it reads its SPU's number (0x1C8) and its
;; workload's id (0x1DC), takes the ready count (getllar and putllc on the
;; CellSpurs' first line, kept at LS 0x100), counts its entry in a shared
;; sequence word, leaves a record, and exits through the address at 0x1E0.
;; When the mode word is not 0 it keeps the ready count and polls through
;; the address at 0x1E4 until the kernel names another workload, leaves what
;; the poll gave, and exits.

(in-package :sys.ps3.lv2)

(hle-reset)
(defparameter *m* #x00200000)
(defparameter *spurs* (+ *m* #x1000))
(defparameter *spurs1* (+ *m* #x3000))     ; an instance of one SPU
(defparameter *attr* (+ *m* #x5000))
(defparameter *prio* (+ *m* #x5400))
(defparameter *wid* (+ *m* #x5410))
(defparameter *pm* (+ *m* #x8000))
(defparameter *pm2* (+ *m* #x9000))        ; the same program at another address: another unique id
(defparameter *res* (+ *m* #xC000))        ; records 16 bytes per SPU; +0x80 the sequence; +0x100 the mode; +0x200 polls
(defparameter *res1* (+ *m* #xC400))

(defun spu-sym (x)
  "X, a mnemonic or a label written in this package, as the SPU assembler's symbol"
  (if (and (symbolp x) x (not (keywordp x))) (intern (symbol-name x) :isa.spu) x))

(defun dma (cmd lsa-reg ea-reg size)
  "CMD on SIZE bytes between the LS address in LSA-REG and the EA in EA-REG, tag 0, waited for"
  `((wrch 16 ,lsa-reg) (il 60 0) (wrch 17 60) (wrch 18 ,ea-reg) (il 61 ,size) (wrch 19 61) (wrch 20 60)
    (il 62 ,cmd) (wrch 21 62) (il 63 1) (wrch 22 63) (il 63 2) (wrch 23 63) (rdch 64 24)))

(defun atomic (cmd lsa-reg ea-reg)
  "getllar (0xD0) or putllc (0xB4) of the line at the EA in EA-REG and the LS address in LSA-REG; r24 the status"
  `((wrch 16 ,lsa-reg) (il 60 0) (wrch 17 60) (wrch 18 ,ea-reg) (il 62 ,cmd) (wrch 21 62) (rdch 24 27)))

(defparameter *w-asm*
  `((fsmbi 9 #xF000)                                          ; the preferred word's mask
    (lqa 10 #x1C0) (rotqbyi 10 10 8) (and 10 10 9)            ; r10 the SPU's number
    (lqa 11 #x1D0) (rotqbyi 11 11 12) (and 11 11 9)           ; r11 the workload's id
    (rotqbyi 12 4 4) (and 12 12 9)                            ; r12 the workload's argument: the results
    (lqa 22 #x1C0) (rotqbyi 22 22 4) (and 22 22 9)            ; r22 the CellSpurs
    (ori 50 5 0)                                              ; r50 the poll status of the entry
    ;; the mode word
    (ila 37 #x2200) (ai 38 12 #x100)
    ,@(dma #x40 37 38 16)
    (lqa 39 #x2200)
    (brnz 39 count-it)
    ;; mode 0: the ready count of the workload becomes 0
    (ila 20 #x100)
    take
    ,@(atomic #xD0 20 22)
    (lqa 26 #x100) (il 25 0) (cbd 27 0 11) (shufb 26 25 26 27) (stqa 26 #x100)
    ,@(atomic #xB4 20 22)
    (brnz 24 take)
    count-it
    ;; the sequence word, one more
    (ila 30 #x2000) (ai 31 12 #x80)
    count
    ,@(atomic #xD0 30 31)
    (lqa 32 #x2000) (il 33 1) (and 33 33 9) (a 32 32 33) (stqa 32 #x2000)
    ,@(atomic #xB4 30 31)
    (brnz 24 count)
    ;; the record: sequence, workload, poll status, SPU
    (and 32 32 9) (rotqmbyi 34 11 -4) (or 32 32 34) (rotqmbyi 34 50 -8) (or 32 32 34)
    (rotqmbyi 34 10 -12) (or 32 32 34) (stqa 32 #x2100)
    (ila 35 #x2100) (shli 36 10 4) (a 36 36 12)
    ,@(dma #x20 35 36 16)
    (brz 39 leave)
    poll
    (il 3 1) (lqa 40 #x1E0) (rotqbyi 40 40 4) (bisl 0 40)
    (ceq 41 3 11)
    (brnz 41 poll)
    (stqa 3 #x2300) (ila 35 #x2300) (ila 42 #x200) (a 36 36 42)
    ,@(dma #x20 35 36 16)
    leave
    (lqa 40 #x1E0) (bisl 0 40)))

(defun put-pm (ea)
  "the policy module W at EA -> its size in bytes"
  (let ((words (isa.spu:spu-assemble (mapcar (lambda (x) (if (consp x) (mapcar #'spu-sym x) (spu-sym x))) *w-asm*)
                                     :origin #xA00)))
    (loop for w in words for a from ea by 4 do (mem-write 32 a w))
    (* 4 (length words))))

(defparameter *pm-size* (put-pm *pm*))
(put-pm *pm2*)

(defun run-spus () (dotimes (i 12) (spu-tick 2000)))
(defun record (res k) (list (mem-read 32 (+ res (* 16 k))) (mem-read 32 (+ res (* 16 k) 4))
                            (mem-read 32 (+ res (* 16 k) 8)) (mem-read 32 (+ res (* 16 k) 12))))
(defun bytes8 (ea) (loop for i below 8 collect (mem-read 8 (+ ea i))))
(defun cs8 (spurs field wid) (mem-read 8 (+ spurs field wid)))
(defun prio (&rest p) (loop for v in p for i from 0 do (mem-write 8 (+ *prio* i) v)) *prio*)
(defun kernel-states (s n) (loop for k below n collect (aref *ks-state* (+ (* 8 s) k))))

(defvar *cpu* (make-cpu))
(defvar *sp* (hle-module "cellSpurs"))

(defun attr (pm size data prio min max)
  "_cellSpursWorkloadAttributeInitialize on *ATTR* -> its result; the ninth argument is on the stack"
  (mem-write 64 (+ (aref (ppu-gpr *cpu*) 1) 48 64) max)
  (call *cpu* *sp* (nid "_cellSpursWorkloadAttributeInitialize") *attr* 1 #x330000 pm size data prio min)
  (r3 *cpu*))
(defun add (spurs)
  (call *cpu* *sp* (nid "cellSpursAddWorkloadWithAttribute") spurs *wid* *attr*)
  (list (r3 *cpu*) (mem-read 32 *wid*)))
(defun ready (spurs wid n)
  (call *cpu* *sp* (nid "cellSpursReadyCountStore") spurs wid n)
  (r3 *cpu*))

(let ((cpu *cpu*) (sp *sp*))
  (progn
    (call cpu sp (nid "cellSpursInitialize") *spurs* 3 100 2 0)
    (check "instance of 3 SPUs" (r3 cpu) cell_ok)
    (check "its CellSpurs: SPUs, 16 ids free, no flag receiver, the flag not set, every SPU idle"
           (list (mem-read 8 (+ *spurs* cs-nspus)) (hexs (mem-read 32 (+ *spurs* cs-enabled)))
                 (mem-read 8 (+ *spurs* cs-flag-receiver)) (hexs (mem-read 32 (+ *spurs* cs-flag)))
                 (mem-read 8 (+ *spurs* cs-spu-idling)))
           (list 3 "0000FFFF" #xFF "FFFFFFFF" 7))

    ;;; the attribute
    (mem-write 64 (+ (aref (ppu-gpr cpu) 1) 48 64) 8)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") 0 1 #x330000 *pm* *pm-size* *res* (prio 1 1 1 1 1 1 1 1) 1)
    (check "attribute at 0" (r3 cpu) cell_spurs_policy_module_error_null_pointer)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") (+ *attr* 4) 1 #x330000 *pm* *pm-size* *res* *prio* 1)
    (check "attribute not aligned" (r3 cpu) cell_spurs_policy_module_error_align)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") *attr* 1 #x330000 0 *pm-size* *res* *prio* 1)
    (check "no policy module" (r3 cpu) cell_spurs_policy_module_error_null_pointer)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") *attr* 1 #x330000 (+ *pm* 8) *pm-size* *res* *prio* 1)
    (check "policy module not aligned" (r3 cpu) cell_spurs_policy_module_error_align)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") *attr* 1 #x330000 *pm* *pm-size* *res* *prio* 0)
    (check "minimum contention 0" (r3 cpu) cell_spurs_policy_module_error_inval)
    (call cpu sp (nid "_cellSpursWorkloadAttributeInitialize") *attr* 1 #x330000 *pm* *pm-size* *res*
          (prio 1 1 16 1 1 1 1 1) 1)
    (check "a priority of 16" (r3 cpu) cell_spurs_policy_module_error_inval)
    (check "attribute: module, size, argument, priorities, contention 1 to 2"
           (list (attr *pm* *pm-size* *res* (prio 1 2 0 1 1 1 1 1) 1 2) (hexs (mem-read 32 (+ *attr* 8))) (mem-read 32 (+ *attr* 12)) (hexs (mem-read 64 (+ *attr* 16)))
                 (bytes8 (+ *attr* 24)) (mem-read 32 (+ *attr* 32)) (mem-read 32 (+ *attr* 36)))
           (list cell_ok (hexs *pm*) *pm-size* (hexs *res*) (list 1 2 0 1 1 1 1 1) 1 2))
    (call cpu sp (nid "cellSpursWorkloadAttributeSetName") 0 (+ *m* #x100) (+ *m* #x110))
    (check "name of no attribute" (r3 cpu) cell_spurs_policy_module_error_null_pointer)
    (call cpu sp (nid "cellSpursWorkloadAttributeSetName") *attr* (+ *m* #x100) (+ *m* #x110))
    (check "name" (list (r3 cpu) (hexs (mem-read 32 (+ *attr* 40))) (hexs (mem-read 32 (+ *attr* 44))))
           (list cell_ok (hexs (+ *m* #x100)) (hexs (+ *m* #x110))))

    ;;; the workload
    (call cpu sp (nid "cellSpursAddWorkloadWithAttribute") *spurs* *wid* 0)
    (check "add with no attribute" (r3 cpu) cell_spurs_policy_module_error_null_pointer)
    (call cpu sp (nid "cellSpursAddWorkloadWithAttribute") *spurs* 0 *attr*)
    (check "add with no place for the id" (r3 cpu) cell_spurs_policy_module_error_null_pointer)
    (call cpu sp (nid "cellSpursAddWorkloadWithAttribute") (+ *spurs* #x40) *wid* *attr*)
    (check "add to an instance not aligned" (r3 cpu) cell_spurs_policy_module_error_align)
    (call cpu sp (nid "cellSpursAddWorkloadWithAttribute") (+ *m* #x20000) *wid* *attr*)
    (check "add to no instance" (r3 cpu) cell_spurs_policy_module_error_stat)
    (mem-write 32 *attr* 2)
    (call cpu sp (nid "cellSpursAddWorkloadWithAttribute") *spurs* *wid* *attr*)
    (check "attribute revision 2" (r3 cpu) cell_spurs_policy_module_error_inval)
    (mem-write 32 *attr* 1)
    (check "workload 0" (add *spurs*) (list cell_ok 0))
    (let ((info (wkl-info *spurs* 0)))
      (check "its CellSpurs: runnable, enabled, module, argument, size, unique id 0, priorities, contention 1 to 2, names"
             (list (cs8 *spurs* cs-state 0) (hexs (mem-read 32 (+ *spurs* cs-enabled))) (hexs (mem-read 64 info))
                   (hexs (mem-read 64 (+ info 8))) (mem-read 32 (+ info #x10)) (mem-read 8 (+ info #x14))
                   (bytes8 (+ info #x18))
                   (cs8 *spurs* cs-min-contention 0) (cs8 *spurs* cs-max-contention 0)
                   (hexs (mem-read 64 (+ *spurs* cs-names))) (hexs (mem-read 64 (+ *spurs* cs-names 8))))
             (list wkl-state-runnable "8000FFFF" (hexs *pm*) (hexs *res*) *pm-size* 0 (list 1 2 0 1 1 1 1 1) 1 2
                   (hexs (+ *m* #x100)) (hexs (+ *m* #x110)))))
    (run-spus)
    (check "nothing ready: no SPU of the pool taken" (kernel-states 0 3) (list ks-none ks-none ks-none))

    ;;; the ready count
    (check "ready count of workload 16" (ready *spurs* 16 1) cell_spurs_policy_module_error_inval)
    (check "ready count 256" (ready *spurs* 0 256) cell_spurs_policy_module_error_inval)
    (check "ready count of a workload not added" (ready *spurs* 5 1) cell_spurs_policy_module_error_srch)
    (check "ready count of no instance" (ready 0 0 1) cell_spurs_policy_module_error_null_pointer)
    (check "ready count 1" (list (ready *spurs* 0 1) (cs8 *spurs* cs-ready 0) (cs8 *spurs* cs-contention 0)
                                 (kernel-states 0 3) (mem-read 8 (+ *spurs* cs-spu-idling)))
           ;; one SPU asked for: SPU 0 enters, SPU 1 (priority 2) is not asked, SPU 2's priority is 0
           (list cell_ok 1 1 (list ks-workload ks-none ks-none) 6))
    (run-spus)
    (check "the module ran once on SPU 0: sequence 1, workload 0, poll status ready count, SPU 0"
           (list (record *res* 0) (record *res* 1) (record *res* 2))
           (list (list 1 0 wkl-poll-ready-count 0) (list 0 0 0 0) (list 0 0 0 0)))
    (check "it took the ready count and left: contention 0, the SPU parked, idle again"
           (list (cs8 *spurs* cs-ready 0) (cs8 *spurs* cs-contention 0) (kernel-states 0 3)
                 (mem-read 8 (+ *spurs* cs-spu-idling)))
           (list 0 0 (list ks-idle ks-none ks-none) 7))

    ;;; idle SPUs
    (call cpu sp (nid "cellSpursRequestIdleSpu") *spurs* 0 8)
    (check "8 idle SPUs asked for" (r3 cpu) cell_spurs_core_error_inval)
    (call cpu sp (nid "cellSpursRequestIdleSpu") *spurs* 3 1)
    (check "idle SPUs for a workload not added" (r3 cpu) cell_spurs_core_error_srch)
    (call cpu sp (nid "cellSpursRequestIdleSpu") *spurs* 0 7)
    (check "7 idle SPUs asked for" (list (r3 cpu) (cs8 *spurs* cs-idle-request 0) (kernel-states 0 3))
           (list cell_ok 7 (list ks-idle ks-none ks-none)))
    (check "ready count 1 with idle SPUs asked for: SPUs 0 and 1 enter (2 at most), not SPU 2 (priority 0)"
           (list (ready *spurs* 0 1) (cs8 *spurs* cs-contention 0) (kernel-states 0 3))
           (list cell_ok 2 (list ks-workload ks-workload ks-none)))
    (run-spus)
    (check "both ran: SPU 0 by the ready count, SPU 1 as an idle SPU"
           (list (record *res* 0) (record *res* 1) (cs8 *spurs* cs-contention 0) (kernel-states 0 3))
           (list (list 2 0 wkl-poll-ready-count 0) (list 3 0 0 1) 0 (list ks-idle ks-idle ks-none)))
    (call cpu sp (nid "cellSpursSetPriorities") *spurs* 0 (prio 0 0 3 0 0 0 0 0))
    (check "priorities set" (list (r3 cpu) (bytes8 (+ (wkl-info *spurs* 0) #x18)))
           (list cell_ok (list 0 0 3 0 0 0 0 0)))
    (call cpu sp (nid "cellSpursSetPriorities") *spurs* 0 (prio 0 0 16 0 0 0 0 0))
    (check "a priority of 16 set" (r3 cpu) cell_spurs_core_error_inval)
    (call cpu sp (nid "cellSpursSetPriorities") *spurs* 9 (prio 1 1 1 1 1 1 1 1))
    (check "priorities of a workload not added" (r3 cpu) cell_spurs_core_error_srch)
    (ready *spurs* 0 1)
    (run-spus)
    (check "now only SPU 2 runs it" (list (record *res* 2) (kernel-states 0 3))
           (list (list 4 0 wkl-poll-ready-count 2) (list ks-idle ks-idle ks-idle)))

    ;;; an instance of one SPU: two workloads, priorities, the poll
    (call cpu sp (nid "cellSpursInitialize") *spurs1* 1 100 2 0)
    (attr *pm* *pm-size* *res1* (prio 8 0 0 0 0 0 0 0) 1 1)
    (check "workload A, priority 8" (add *spurs1*) (list cell_ok 0))
    (attr *pm2* *pm-size* (+ *res1* #x400) (prio 2 0 0 0 0 0 0 0) 1 1)
    (check "workload B, priority 2 (served first), the module at another address" (add *spurs1*) (list cell_ok 1))
    (attr *pm* *pm-size* (+ *res1* #x800) (prio 1 0 0 0 0 0 0 0) 1 1)
    (check "workload C, with A's module" (add *spurs1*) (list cell_ok 2))
    (check "unique ids: A 0, B 1, C A's"
           (list (mem-read 8 (+ (wkl-info *spurs1* 0) #x14)) (mem-read 8 (+ (wkl-info *spurs1* 1) #x14))
                 (mem-read 8 (+ (wkl-info *spurs1* 2) #x14)))
           (list 0 1 0))
    ;; both ready before the SPU looks: the ready counts written as an SPU would, the kernel not told
    (mem-write 8 (+ *spurs1* cs-ready 0) 1)
    (mem-write 8 (+ *spurs1* cs-ready 1) 1)
    (run-spus)
    (check "B ran before A"
           (list (record (+ *res1* #x400) 0) (record *res1* 0) (kernel-states 1 1))
           (list (list 1 1 wkl-poll-ready-count 0) (list 1 0 wkl-poll-ready-count 0) (list ks-idle)))
    ;; A stays and polls; B becomes ready: the poll names B, A leaves, B runs
    (mem-write 32 (+ *res1* #x100) 1)
    (ready *spurs1* 0 1)
    (run-spus)
    (check "A polls: still in it, nothing about to switch"
           (list (kernel-states 1 1) (cs8 *spurs1* cs-contention 0) (cs8 *spurs1* cs-pending 1)
                 (mem-read 32 (+ *res1* #x200)))
           (list (list ks-workload) 1 0 0))
    (ready *spurs1* 1 1)
    (spu-tick 2000)
    (check "B ready: A's next poll names it, the SPU is about to switch to it"
           (list (cs8 *spurs1* cs-pending 1) (cs8 *spurs1* cs-contention 0)) (list 1 1))
    (run-spus)
    (check "the poll gave B and its status; A left; B ran and left; A, still ready, is entered again"
           (list (mem-read 32 (+ *res1* #x200)) (mem-read 32 (+ *res1* #x204)) (record (+ *res1* #x400) 0)
                 (record *res1* 0) (cs8 *spurs1* cs-pending 1) (cs8 *spurs1* cs-contention 0)
                 (cs8 *spurs1* cs-contention 1) (kernel-states 1 1))
           (list 1 wkl-poll-ready-count (list 2 1 wkl-poll-ready-count 0) (list 3 0 wkl-poll-ready-count 0) 0 1 0
                 (list ks-workload)))
    ;; A's ready count taken away: its poll names no workload, and it leaves
    (mem-write 32 (+ *res1* #x100) 0)
    (mem-write 8 (+ *spurs1* cs-ready 0) 0)
    (run-spus)
    (check "A not ready any more: its poll gave the system service, the SPU is parked"
           (list (mem-read 32 (+ *res1* #x200)) (cs8 *spurs1* cs-contention 0) (kernel-states 1 1))
           (list spurs-sys-service 0 (list ks-idle)))

    ;;; the workload flag
    (call cpu sp (nid "cellSpursGetWorkloadFlag") *spurs1* *wid*)
    (check "the flag's address" (list (r3 cpu) (hexs (mem-read 32 *wid*))) (list cell_ok (hexs (+ *spurs1* #x60))))
    (call cpu sp (nid "_cellSpursWorkloadFlagReceiver") *spurs1* 2 0)
    (check "C gives the flag up before it has it" (r3 cpu) cell_spurs_policy_module_error_perm)
    (call cpu sp (nid "_cellSpursWorkloadFlagReceiver") *spurs1* 2 1)
    (check "C receives the flag" (list (r3 cpu) (mem-read 8 (+ *spurs1* cs-flag-receiver))) (list cell_ok 2))
    (call cpu sp (nid "_cellSpursWorkloadFlagReceiver") *spurs1* 1 1)
    (check "B asks for it too" (r3 cpu) cell_spurs_policy_module_error_busy)
    (mem-write 32 (+ *spurs1* cs-flag) 0)          ; the flag set, as SPU code sets it
    (run-spus)
    (check "the flag woke C: poll status flag; the flag is not set again"
           (list (record (+ *res1* #x800) 0) (hexs (mem-read 32 (+ *spurs1* cs-flag))))
           (list (list 1 2 wkl-poll-flag 0) "FFFFFFFF"))
    (call cpu sp (nid "_cellSpursWorkloadFlagReceiver") *spurs1* 2 0)
    (check "C gives the flag up" (list (r3 cpu) (mem-read 8 (+ *spurs1* cs-flag-receiver))) (list cell_ok #xFF))

    ;;; what the game reads back
    (let ((info (+ *m* #x6000)))
      (call cpu sp (nid "cellSpursGetInfo") *spurs* 0)
      (check "info to 0" (r3 cpu) cell_spurs_core_error_null_pointer)
      (call cpu sp (nid "cellSpursGetInfo") *spurs* info)
      (check "the instance's info: 3 SPUs, priorities 100 and 2, no exit without work, first version, handler threads none"
             (list (r3 cpu) (mem-read 32 info) (mem-read 32 (+ info 4)) (mem-read 32 (+ info 8)) (mem-read 8 (+ info 12))
                   (mem-read 8 (+ info 13)) (hexs (mem-read 64 (+ info #x48))))
             (list cell_ok 3 100 2 0 0 "FFFFFFFF"))
      (call cpu sp (nid "cellSpursGetWorkloadInfo") *spurs1* 7 info)
      (check "info of a workload not added" (r3 cpu) cell_spurs_policy_module_error_srch)
      (mem-write 8 (+ *spurs1* cs-ready 1) 0)
      (call cpu sp (nid "cellSpursGetWorkloadInfo") *spurs1* 1 info)
      (check "B's info: argument, priorities, module and size, contention 0 of 1 to 1, ready count"
             (list (r3 cpu) (hexs (mem-read 64 info)) (bytes8 (+ info 8))
                   (hexs (mem-read 32 (+ info #x10))) (mem-read 32 (+ info #x14)) (mem-read 8 (+ info #x20))
                   (mem-read 8 (+ info #x21)) (mem-read 8 (+ info #x22)) (mem-read 8 (+ info #x23)))
             (list cell_ok (hexs (+ *res1* #x400)) (list 2 0 0 0 0 0 0 0) (hexs *pm2*) *pm-size* 0 1 1 0)))
    (call cpu sp (nid "cellSpursSetExceptionEventHandler") *spurs1* 1 #x12340 #x56780)
    (check "B's exception handler kept"
           (list (r3 cpu) (hexs (mem-read 64 (+ *spurs1* cs-sync 128))) (hexs (mem-read 64 (+ *spurs1* cs-sync 136))))
           (list cell_ok "00012340" "00056780"))

    ;;; shutdown
    (call cpu sp (nid "cellSpursRemoveWorkload") *spurs1* 1)
    (check "B removed while it can run" (r3 cpu) cell_spurs_policy_module_error_stat)
    (call cpu sp (nid "cellSpursShutdownWorkload") *spurs1* 9)
    (check "shutdown of a workload not added" (r3 cpu) cell_spurs_policy_module_error_stat)
    (call cpu sp (nid "cellSpursShutdownWorkload") *spurs1* 1)
    (check "B shut down, on no SPU: removable at once"
           (list (r3 cpu) (cs8 *spurs1* cs-state 1) (cs8 *spurs1* cs-event 1)) (list cell_ok wkl-state-removable 1))
    (check "a ready count for it" (ready *spurs1* 1 1) cell_spurs_policy_module_error_stat)
    (call cpu sp (nid "cellSpursWaitForWorkloadShutdown") *spurs1* 1)
    (check "the wait ends at once" (r3 cpu) cell_ok)
    (call cpu sp (nid "cellSpursWaitForWorkloadShutdown") *spurs1* 1)
    (check "a second wait" (r3 cpu) cell_spurs_policy_module_error_stat)
    (call cpu sp (nid "cellSpursRemoveWorkload") *spurs1* 1)
    (check "B removed: its id free" (list (r3 cpu) (hexs (mem-read 32 (+ *spurs1* cs-enabled))) (cs8 *spurs1* cs-state 1))
           (list cell_ok "A000FFFF" wkl-state-non-existent))
    ;; A stays in its poll loop; the shutdown reaches it at its next poll
    (mem-write 32 (+ *res1* #x100) 1)
    (ready *spurs1* 0 1)
    (run-spus)
    (call cpu sp (nid "cellSpursShutdownWorkload") *spurs1* 0)
    (check "A shut down while on the SPU: shutting down, active on SPU 0, the system service asked for there"
           (list (r3 cpu) (cs8 *spurs1* cs-state 0) (cs8 *spurs1* cs-status 0) (mem-read 8 (+ *spurs1* cs-srv-message)))
           (list cell_ok wkl-state-shutting-down 1 1))
    (call cpu sp (nid "cellSpursRemoveWorkload") *spurs1* 0)
    (check "A removed while it shuts down" (r3 cpu) cell_spurs_policy_module_error_busy)
    (run-spus)
    (check "its poll gave the system service; it left; removable"
           (list (mem-read 32 (+ *res1* #x200)) (cs8 *spurs1* cs-state 0) (cs8 *spurs1* cs-status 0)
                 (mem-read 8 (+ *spurs1* cs-srv-message)) (cs8 *spurs1* cs-contention 0) (kernel-states 1 1))
           (list spurs-sys-service wkl-state-removable 0 0 0 (list ks-idle)))

    ;;; ids shared with tasksets; 16 workloads
    (let ((taskset (+ *m* #x10000)))
      (call cpu sp (nid "cellSpursCreateTaskset") *spurs1* taskset 0 (prio 1 1 1 1 1 1 1 1) 1)
      (check "a taskset takes the free id 1; its workload: the firmware's taskset module"
             (list (r3 cpu) (mem-read 32 (+ taskset ts-wid)) (hexs (mem-read 64 (wkl-info *spurs1* 1)))
                   (hexs (mem-read 64 (+ (wkl-info *spurs1* 1) 8))) (aref *wkl-kind* (+ 16 1)))
             (list cell_ok 1 (hexs spurs-image-taskset) (hexs taskset) wkl-kind-taskset))
      (mem-write 8 (+ *spurs1* cs-ready 1) 1)
      (run-spus)
      (check "the kernel does not enter a taskset's module" (kernel-states 1 1) (list ks-idle))
      (mem-write 8 (+ *spurs1* cs-ready 1) 0))
    (attr *pm* *pm-size* *res* (prio 1 1 1 1 1 1 1 1) 1 1)
    (check "13 more workloads" (loop repeat 13 collect (second (add *spurs1*))) (list 3 4 5 6 7 8 9 10 11 12 13 14 15))
    (check "a 17th" (add *spurs1*) (list cell_spurs_policy_module_error_again 16))

    ;;; the end of an instance
    (call cpu sp (nid "cellSpursFinalize") *spurs1*)
    (check "finalize: the kernel's SPU back in the pool" (list (r3 cpu) (kernel-states 1 1) (aref *sp-game-wkl* 1))
           (list cell_ok (list ks-none) 0))))
