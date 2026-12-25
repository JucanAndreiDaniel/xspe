;;;; sp.lisp - the RSP's interface: DMEM and IMEM, the SP registers, their DMA, status, signals, semaphore; the RSP's runs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [AETHER64] src/rsp/rsp.c (the SP interface and its DMA) and
;;;; src/rsp/rsp_core.c (rsp_run, rsp_sync, the BREAK), include/aether64/
;;;; rsp.h and n64.h (n64_advance) ([N64BREW] "Reality Signal Processor").
;;;;
;;;; DMEM and IMEM are 4 KiB each at 0400_0000h and 0400_1000h of the core's
;;;; guest memory, mirrored through 0400_0000h-0403_FFFFh for the CPU. The
;;;; registers at 0404_0000h:
;;;;
;;;;   00h SP_MEM_ADDR   the DMEM/IMEM address (bit 12 selects IMEM)
;;;;   04h SP_DRAM_ADDR  the RDRAM address
;;;;   08h SP_RD_LEN     written: a DMA RDRAM -> SP memory
;;;;   0Ch SP_WR_LEN     written: a DMA SP memory -> RDRAM
;;;;   10h SP_STATUS     read: halt (0), broke (1), DMA busy (2) and full (3),
;;;;                     IO full (4), single step (5), interrupt on break (6),
;;;;                     the signals 0-7 (7-14); written: clear/set pairs
;;;;   14h SP_DMA_FULL, 18h SP_DMA_BUSY
;;;;   1Ch SP_SEMAPHORE  read: the value, then it is set; written: cleared
;;;;   0408_0000h SP_PC  (12 bits), 0408_0004h SP_IBIST
;;;;
;;;; A DMA length register packs three fields: bits 11:0 the bytes of a row
;;;; less one (rounded up to 8), 19:12 the rows less one, 31:20 the RDRAM
;;;; bytes skipped between rows. The SP side wraps in its 4 KiB bank. Data
;;;; is copied at once; in LLE a 2-deep DMA queue tracks SP_DMA_BUSY and
;;;; SP_DMA_FULL timing across RCP cycles and EV-SP-DMA, and RDRAM's hidden
;;;; ninth bits are updated on SP -> RDRAM transfers. Then the address
;;;; registers point past it and the length reads FF8h with the count 0.
;;;;
;;;; The RSP (src/isa/mips, model rsp) runs at the RCP's clock, 2/3 of the
;;;; CPU's: after each CPU step of N PClocks it gets 2N/3 RCP cycles, one
;;;; instruction a cycle (its pipeline's stalls are not described), so the
;;;; two processors run in step; on a host thread of its own (rspunit.lisp)
;;;; it gets them a window of PClocks at a time. Its own accesses to these registers (its
;;;; COP0, RSP-COP0-READ and -WRITE) and its DMEM and IMEM are the same
;;;; state the CPU sees. A BREAK (+exc-break+ in mips-exc) halts it, sets
;;;; BROKE and, with interrupt on break, raises the SP interrupt; an MTC0 of
;;;; its own that halts it leaves +rsp-halt+ (bus.lisp), which ends its
;;;; run. The machine clears mips-exc before the RSP runs again.
;;;;
;;;; A task done in HLE (the n64-gfx switch, src/sys/n64/gfx): when the
;;;; CPU starts the RSP (SP_STATUS's halt cleared), RSP-HLE-START may watch
;;;; the boot (*RSP-HLE* 2): the RSP runs rspboot, and RSP-HLE-BOOTED sees
;;;; each step. At the microcode's start the HLE may take the task (1):
;;;; then the RSP does not run its instructions until RSP-HLE-FINISH, at
;;;; the event EV-SP-TASK, has done the task and ended it as the microcode
;;;; would (or given the rest of it to the RSP). These are defined again by
;;;; the HLE area; here they do nothing. SP-DMA-WRITTEN tells the HLE's
;;;; check build of each word a DMA writes to RDRAM.
;;;;
;;;; A build that recompiles the RSP (src/rec/n64x86.lisp, on x86-64)
;;;; defines RSP-BLOCK-STEPS again: the run takes its blocks,
;;;; each no longer than what is left of the budget, so that they run the
;;;; same instructions in the same cycles as steps; and RSP-IMEM-WRITTEN,
;;;; which every write into IMEM calls (a DMA, the CPU's stores, the boot),
;;;; so that its blocks, kept by their words, are compared again.
;;;;
;;;; LLE only: SP_STATUS.SSTEP single-stepping (bit 5), the 2-deep SP DMA
;;;; queue timing (SP_DMA_BUSY and SP_DMA_FULL), SP_IBIST at 0408_0004h,
;;;; and RDRAM's hidden ninth bits on SP -> RDRAM DMAs.

(in-package :sys.n64)


(defconstant sp-halt #x1)
(defconstant sp-broke #x2)
(defconstant sp-dma-busy #x4)
(defconstant sp-dma-full #x8)
(defconstant sp-single-step #x20)
(defconstant sp-intr-break #x40)

;; the CPU has them at 0404_0000h, the RSP by number (MFC0, MTC0 of 0 to 7: the offset is four times the number)
(defdevice sp :size #x20)
(defdevreg sp mem-addr #x00 :keep #x1FF8)
(defdevreg sp dram-addr #x04 :keep #x00FFFFF8)
(defdevreg sp rd-len #x08 :write ((sp-dma v 0)))
(defdevreg sp wr-len #x0C :write ((sp-dma v 1)))
(build-case
  (:hle
   (defdevreg sp status #x10 :reset sp-halt
     :fields ((halt 0 1 :clear-set 0 :keep) (broke 1 1 :clear-by 2) (dma-busy 2 1 :ro) (dma-full 3 1 :ro) (io-full 4 1 :ro)
              (clear-interrupt 3 1 :act ((unless (logbitp 4 v) (mi-clear +mi-sp+))))
              (set-interrupt 4 1 :act ((unless (logbitp 3 v) (mi-raise +mi-sp+))))
              (single-step 5 1 :clear-set 5 :keep) (interrupt-on-break 6 1 :clear-set 7 :keep) (signals 7 8 :clear-set 9 :keep))
     :write ((when (and (logbitp 0 v) (not (logbitp 1 v)) (/= (logand old sp-halt) 0)) (sp-started))))
   (defdevreg sp dma-full #x14 :access :ro :read (devfield sp status dma-full))
   (defdevreg sp dma-busy #x18 :access :ro :read (devfield sp status dma-busy)))
  (t
   ;; LLE: SP_STATUS.DMA_BUSY/DMA_FULL move with RCP time as the 2-deep SP DMA queue drains
   (defdevreg sp status #x10 :reset sp-halt :moves t
     :fields ((halt 0 1 :clear-set 0 :keep) (broke 1 1 :clear-by 2) (dma-busy 2 1 :ro) (dma-full 3 1 :ro) (io-full 4 1 :ro)
              (clear-interrupt 3 1 :act ((unless (logbitp 4 v) (mi-clear +mi-sp+))))
              (set-interrupt 4 1 :act ((unless (logbitp 3 v) (mi-raise +mi-sp+))))
              (single-step 5 1 :clear-set 5 :keep) (interrupt-on-break 6 1 :clear-set 7 :keep) (signals 7 8 :clear-set 9 :keep))
     :write ((when (and (logbitp 0 v) (not (logbitp 1 v)) (/= (logand old sp-halt) 0)) (sp-started))))
   (defdevreg sp dma-full #x14 :access :ro :moves t :read (devfield sp status dma-full))
   (defdevreg sp dma-busy #x18 :access :ro :moves t :read (devfield sp status dma-busy))))
(defdevreg sp semaphore #x1C :access :ro :slot t                 ; a read takes it, a write gives it back
  :read (let ((was (devreg sp semaphore))) (setf (devreg sp semaphore) 1) was) :read-acts t
  :write ((setf (devreg sp semaphore) 0)))
(define-device-access sp)

;; at 0408_0000h
(defdevice sp-pc :size 8)
(defdevreg sp-pc pc #x00 :keep 0 :read (logand (mips-pc *rsp*) #xFFC) :write ((rsp-set-pc *rsp* (logand v #xFFC))))
;; LLE: SP_IBIST at 0408_0004h (IMEM built-in self-test: CHECK bit 0, GO bit 1 -> DONE bit 2, CLEAR bit 2;
;; [N64BREW] "Reality Signal Processor/Interface"; hardware diagnostics only)
(build-case
  (:hle nil)
  (t
   (defdevreg sp-pc ibist #x04 :keep 0 :slot t
     :write ((let ((cur (devreg sp-pc ibist)))
               (declare (type u32 cur))
               (if (logbitp 2 v)
                   (setq cur (logand cur 1))                         ; CLEAR: clears GO, DONE and FAIL
                   (progn
                     (setq cur (logior (logand cur #x7E) (logand v 1))) ; CHECK
                     (when (logbitp 1 v)
                       (setq cur (logior cur 6)))))                  ; GO -> DONE immediately (healthy IMEM)
               (setf (devreg sp-pc ibist) cur))))))
(define-device-access sp-pc)

(declaim (type u32 *rsp-budget* *sp-rdram-writes* *sp-dma-rem* *sp-dma-q-rem*)
         (type u64 *rsp-insns* *sp-dma-sched-now* *sp-dma-sched-insns*)
         (type u8 *sp-dma-depth*))
(defparameter *rsp-budget* 0)          ; RCP cycles owed, in thirds of a PClock
(defparameter *sp-rdram-writes* 0)     ; SP DMA writes into RDRAM (lets CPU idle skip notice RDRAM writes)
(defparameter *rsp-insns* 0)
(defparameter *sp-dma-depth* 0)        ; LLE: 0 idle, 1 active DMA (DMA_BUSY), 2 active + queued (DMA_FULL)
(defparameter *sp-dma-rem* 0)          ; LLE: RCP cycles remaining on active SP DMA
(defparameter *sp-dma-q-rem* 0)        ; LLE: RCP cycles of queued second SP DMA
(defparameter *sp-dma-sched-now* 0)    ; LLE: CPU *NOW* when EV-SP-DMA was last armed/caught up
(defparameter *sp-dma-sched-insns* 0)  ; LLE: *RSP-INSNS* when EV-SP-DMA was last armed/caught up
(declaim (type u8 *rsp-hle* *rsp-yield-on-obs* *rsp-idle-stopped*))
(defparameter *rsp-hle* 0)             ; 1: a task in HLE runs, the RSP's instructions wait;
                                       ; 2: rspboot runs on the RSP, RSP-HLE-BOOTED sees each step
(defparameter *rsp-yield-on-obs* 0)    ; 1 while RSP runs ahead of an idling CPU (bus.lisp yields on MI/DMA/event)
(defparameter *rsp-idle-stopped* 0)    ; 1 when RSP-RUN-UNTIL-OBS stopped early on an observable change

(declaim (notinline rsp-hle-start rsp-hle-booted rsp-hle-finish))
(defun rsp-hle-start () 0)             ; defined again by src/sys/n64/gfx: 2 when it watches the boot
(defun rsp-hle-booted (pc)             ; the RSP stepped from PC: 1 when the HLE takes the task
  (declare (type u32 pc) (ignore pc))
  0)
(defun rsp-hle-finish () nil)          ; the task's end (the event EV-SP-TASK)
(declaim (notinline sp-dma-written))
(defun sp-dma-written (a v)              ; the graphics HLE's check: a DMA wrote V at RDRAM A
  (declare (type u32 a) (type u64 v) (ignore a v))
  nil)
(declaim (type u8 *rsp-imem-new*) (notinline rsp-block-steps rsp-imem-written))
(defparameter *rsp-imem-new* 1 "1: IMEM was written since the runner looked at it")
(define-run-variables *rsp-imem-new*)
(defmacro rsp-imem-changed (addr nbytes)
  `(progn (setq *rsp-imem-new* 1) (rsp-imem-written ,addr ,nbytes)))
(defun rsp-block-steps (cpu max)         ; defined again by the RSP's recompiler (header): instructions run, 0 none
  (declare (type mips cpu) (type u32 max) (ignore cpu max))
  0)
(defun rsp-imem-written (addr nbytes)    ; NBYTES written at IMEM offset ADDR (wrapping); defined again (header)
  (declare (type u32 addr nbytes) (ignore addr nbytes))
  nil)

(defun sp-reset ()
  (sp-registers-reset)
  (build-case (:hle nil) (t (sp-pc-registers-reset)))
  (setq *rsp-budget* 0 *sp-rdram-writes* 0 *rsp-insns* 0 *rsp-hle* 0
        *sp-dma-depth* 0 *sp-dma-rem* 0 *sp-dma-q-rem* 0
        *sp-dma-sched-now* 0 *sp-dma-sched-insns* 0
        *rsp-yield-on-obs* 0 *rsp-idle-stopped* 0 *rsp-host-until* 0)
  (guest-zero +dmem+ #x2000)
  (rsp-imem-changed 0 #x1000)
  (rsp-set-pc *rsp* 0)
  nil)

(defun sp-dma-update-status ()
  "LLE: reflect the 2-deep SP DMA queue depth in SP_STATUS.DMA_BUSY and SP_STATUS.DMA_FULL"
  (set-devfield sp status dma-busy (if (> *sp-dma-depth* 0) 1 0))
  (set-devfield sp status dma-full (if (>= *sp-dma-depth* 2) 1 0))
  nil)

(defun sp-dma-schedule ()
  "LLE: schedule EV-SP-DMA on the CPU thread for any active SP DMA (called directly or via RSP-SP-DMA-SYNC)"
  (build-case
    (:hle nil)
    (t (when (and (> *sp-dma-depth* 0) (> *sp-dma-rem* 0))
         (setq *sp-dma-sched-now* *now*
               *sp-dma-sched-insns* *rsp-insns*)
         (sched-in ev-sp-dma (ceiling (* *sp-dma-rem* 3) 2)))))
  nil)

(defun sp-dma-tick (rcp-cycles)
  "LLE: advance the 2-deep SP DMA queue by RCP-CYCLES while the RSP runs, so microcode polling
   SP_DMA_BUSY/SP_DMA_FULL sees completion in step without waiting for a CPU event"
  (declare (type u32 rcp-cycles))
  (when (> *sp-dma-depth* 0)
    (let ((left rcp-cycles))
      (declare (type u32 left))
      (loop while (and (> *sp-dma-depth* 0) (> left 0)) do
        (if (< left *sp-dma-rem*)
            (progn (setq *sp-dma-rem* (- *sp-dma-rem* left) left 0))
            (progn
              (setq left (- left *sp-dma-rem*))
              (if (>= *sp-dma-depth* 2)
                  (setq *sp-dma-depth* 1 *sp-dma-rem* *sp-dma-q-rem* *sp-dma-q-rem* 0)
                  (setq *sp-dma-depth* 0 *sp-dma-rem* 0)))))
      (sp-dma-update-status)))
  nil)

(defun sp-dma-catchup ()
  "LLE (CPU thread): advance the SP DMA queue by any RCP cycles elapsed while the RSP was halted
   since *SP-DMA-SCHED-NOW* (subtracting cycles already ticked via *RSP-INSNS*)"
  (build-case
    (:hle nil)
    (t (when (> *sp-dma-depth* 0)
         (let* ((dt (if (> *now* *sp-dma-sched-now*) (- *now* *sp-dma-sched-now*) 0))
                (elapsed-rcp (wrap 32 (floor (* dt 2) 3)))
                (ticked-rcp (if (> *rsp-insns* *sp-dma-sched-insns*)
                                (wrap 32 (- *rsp-insns* *sp-dma-sched-insns*))
                                0)))
           (declare (type u64 dt) (type u32 elapsed-rcp ticked-rcp))
           (setq *sp-dma-sched-now* *now*
                 *sp-dma-sched-insns* *rsp-insns*)
           (when (> elapsed-rcp ticked-rcp)
             (sp-dma-tick (- elapsed-rcp ticked-rcp)))))))
  nil)

(defun sp-dma-event ()
  "LLE: EV-SP-DMA fired on the CPU thread: catch up un-ticked RCP cycles and re-arm if a queued
   or still-active SP DMA remains (prevents a stale DMA #1 timer from prematurely completing DMA #2)"
  (build-case
    (:hle nil)
    (t (when (> *sp-dma-depth* 0)
         (sp-dma-catchup)
         (when (> *sp-dma-depth* 0)
           (sp-dma-schedule)))))
  nil)

(defun sp-dma-enqueue (total-bytes)
  "LLE: enqueue a DMA of TOTAL-BYTES into the 2-deep SP DMA queue (approximate RCP cycles
   *(unverified)*: at least 8 RCP cycles, ~3/8 RCP cycles per byte)"
  (declare (type u32 total-bytes))
  (unless (rsp-side-p) (sp-dma-catchup))
  (let ((cycles (max 8 (floor (* total-bytes 3) 8))))
    (declare (type u32 cycles))
    (cond ((= *sp-dma-depth* 0)
           (setq *sp-dma-depth* 1 *sp-dma-rem* cycles))
          ((= *sp-dma-depth* 1)
           (setq *sp-dma-depth* 2 *sp-dma-q-rem* cycles))
          (t
           (setq *sp-dma-q-rem* (wrap 32 (+ *sp-dma-q-rem* cycles)))))
    (sp-dma-update-status)
    (rsp-sp-dma-sync))
  nil)

;;; ---- the RSP's runs ------------------------------------------------------------------------------

(defmacro rsp-runner-steps (max)
  "at most MAX instructions by who runs the RSP -> how many ran; 0: the next one is RSP-STEP's"
  `(unit-steps rsp ,max (rsp-block-steps *rsp* ,max)))

(defun rsp-break ()
  "the RSP ran BREAK"
  (setq *sp-status* (logior *sp-status* sp-halt sp-broke))
  (when (/= (logand *sp-status* sp-intr-break) 0) (mi-raise +mi-sp+))
  nil)

(defmacro rsp-idle-p ()
  "T while the RSP has nothing to run: halted, or its task is done in HLE"
  '(or (/= (logand *sp-status* sp-halt) 0) (build-case (:n64-gfx (= *rsp-hle* 1)) (t nil))))

(defun rsp-run-cycles (cycles)
  "the RSP on by CYCLES PClocks (two RCP cycles for three), or nothing while halted"
  (declare (type u32 cycles))
  (if (rsp-idle-p)
      (setq *rsp-budget* 0)
      (with-time-bucket-id-void ((if (rsp-side-p) +tb-none+ +tb-rsp+))
        (setq *rsp-budget* (+ *rsp-budget* (* cycles 2)))
        (loop while (>= *rsp-budget* 3) do
          (let* ((pc (mips-pc *rsp*))
                 ;; recompiled blocks, unless the HLE watches each step (rspboot) or LLE single-step is armed
                 (n (if (or (build-case (:n64-gfx (= *rsp-hle* 2)) (t nil))
                            ;; LLE: SP_STATUS.SSTEP (bit 5) executes one instruction then halts ([N64BREW] "Reality Signal Processor")
                            (build-case (:hle nil) (t (/= (logand *sp-status* sp-single-step) 0))))
                        0
                        (rsp-runner-steps (floor *rsp-budget* 3)))))
            (declare (type u32 pc n) (ignorable pc))
            (if (= n 0)
                (progn (setq *rsp-budget* (- *rsp-budget* 3) *rsp-insns* (+ *rsp-insns* 1))
                       (rsp-step *rsp*))
                (setq *rsp-budget* (- *rsp-budget* (* 3 n)) *rsp-insns* (+ *rsp-insns* n)))
            ;; LLE: tick active SP DMA queue and halt after one instruction when SP_STATUS.SSTEP is set
            (build-case
              (:hle nil)
              (t (sp-dma-tick (if (= n 0) 1 n))
                 (when (/= (logand *sp-status* sp-single-step) 0)
                   (setq *sp-status* (logior *sp-status* sp-halt)))))
            ;; a stop request: BREAK, or its own MTC0 that halted it (+rsp-halt+, rsp-cop0-write)
            (let ((e (mips-exc *rsp*)))
              (when (/= e 0)
                (setf (mips-exc *rsp*) 0)
                (when (= e +exc-break+) (rsp-break))))
            (when (/= (logand *sp-status* sp-halt) 0)
              (setq *rsp-budget* 0))
            ;; rspboot watched: at the microcode's start the HLE can take the task
            (build-case (:n64-gfx (when (and (= *rsp-hle* 2) (= (rsp-hle-booted pc) 1))
                                    (setq *rsp-budget* 0)))
                        (t nil))))
        (unit-home rsp)))
  nil)

(defmacro rsp-advance (cycles)
  "the CPU spent CYCLES PClocks: the RSP runs as many RCP cycles, unless halted"
  `(when (= (logand *sp-status* sp-halt) 0)
     (rsp-run-cycles ,cycles)))

(defun rsp-run-until-obs (max-rcp b0 cpi)
  "run the RSP alone for up to MAX-RCP instructions while the CPU idles in step, keeping *NOW* at
   the CPU step time of each RSP instruction and stopping on the first instruction that halts the
   RSP, changes *MI-INTR*, writes RDRAM by SP DMA, or changes *NEXT-EVENT* / *RSP-HLE* -> RSP
   instructions executed (sets *RSP-IDLE-STOPPED* to 1 on early stop)"
  (declare (type u32 max-rcp b0 cpi))
  (setq *rsp-idle-stopped* 0)
  (when (or (= max-rcp 0) (rsp-idle-p))
    (return-from rsp-run-until-obs 0))
  (with-time-bucket (:rsp)
    (let ((ran 0) (mi0 *mi-intr*) (ev0 *next-event*) (hle0 *rsp-hle*) (dma0 *sp-rdram-writes*)
          (t0 *now*) (den (* (the u64 2) cpi)))
      (declare (type u32 ran dma0) (type u8 mi0 hle0) (type u64 ev0 t0 den))
      (setq *rsp-yield-on-obs* 1)
      (loop while (< ran max-rcp) do
        ;; RSP instruction (ran + 1) runs during CPU step k (1-indexed) where b0 + 2*cpi*k >= 3*(ran + 1),
        ;; while *now* is at the start of that CPU step: t0 + cpi*(k - 1).
        (let ((step-off (floor (- (* (the u64 3) (+ ran 1)) b0 1) den)))
          (declare (type u64 step-off))
          (setq *now* (+ t0 (* step-off cpi))))
        (let* ((pc (mips-pc *rsp*))
               (n (if (or (build-case (:n64-gfx (= *rsp-hle* 2)) (t nil))
                          ;; LLE: SP_STATUS.SSTEP (bit 5) executes one instruction then halts
                          (build-case (:hle nil) (t (/= (logand *sp-status* sp-single-step) 0))))
                      0
                      (rsp-runner-steps (- max-rcp ran)))))
          (declare (type u32 pc n) (ignorable pc))
          (if (= n 0)
              (progn (setq ran (+ ran 1) *rsp-insns* (+ *rsp-insns* 1))
                     (rsp-step *rsp*))
              (setq ran (+ ran n) *rsp-insns* (+ *rsp-insns* n)))
          ;; LLE: tick active SP DMA queue and halt after one instruction when SP_STATUS.SSTEP is set
          (build-case
            (:hle nil)
            (t (sp-dma-tick (if (= n 0) 1 n))
               (when (/= (logand *sp-status* sp-single-step) 0)
                 (setq *sp-status* (logior *sp-status* sp-halt)))))
          (unit-again rsp)                ; this run may be as long as the CPU has nothing to do
          (let ((e (mips-exc *rsp*)))
            (when (/= e 0)
              (setf (mips-exc *rsp*) 0)
              (when (= e +exc-break+) (rsp-break))))
          (build-case (:n64-gfx (when (and (= *rsp-hle* 2) (= (rsp-hle-booted pc) 1))
                                  (setq *rsp-idle-stopped* 1)))
                      (t nil))
          (when (or (= *rsp-idle-stopped* 1)
                    (/= (logand *sp-status* sp-halt) 0)
                    (/= *mi-intr* mi0)
                    (/= *sp-rdram-writes* dma0)
                    (/= *next-event* ev0)
                    (/= *rsp-hle* hle0))
            (setq *rsp-idle-stopped* 1)
            (return))))
      (unit-home rsp)
      (setq *now* t0 *rsp-yield-on-obs* 0)
      ran)))

;;; ---- the memories, the registers, DMA ------------------------------------------------------------

(defun sp-mem-read (p)
  "the CPU's word of DMEM or IMEM (mirrored)"
  (declare (type u32 p))
  (mem-read 32 (+ +dmem+ (logand p #x1FFC))))

(defun sp-mem-write (p v mask)
  (declare (type u32 p v mask))
  (let ((a (+ +dmem+ (logand p #x1FFC))))
    (mem-write 32 a (logior (logand (mem-read 32 a) (lognot mask)) (logand v mask))))
  (when (logbitp 12 p) (rsp-imem-changed (logand p #xFFC) 4))
  nil)

(defun sp-dma (len-reg to-rdram)
  "a DMA of LEN-REG's rows between SP memory and RDRAM"
  (declare (type u32 len-reg) (type u8 to-rdram))
  (let* ((length (logior (logand len-reg #xFFF) 7))           ; a row's bytes less one
         (count (+ (logand (ash len-reg -12) #xFF) 1))
         (skip (logand (ash len-reg -20) #xFFF))
         (bank (+ +dmem+ (logand *sp-mem-addr* #x1000)))
         (mem (logand *sp-mem-addr* #xFF8))
         (dram (logand *sp-dram-addr* #x00FFFFF8)))
    (declare (type u32 length count skip bank mem dram))
    ;; into IMEM: its recompiled blocks are compared again (header)
    (when (and (= to-rdram 0) (/= (logand *sp-mem-addr* #x1000) 0))
      (rsp-imem-changed mem (* count (+ length 1))))
    (dotimes (row count)
      ;; 8 bytes at a time: both sides are 8-aligned and a row is a multiple of 8
      (when (and (= to-rdram 1) (< dram *rdram-size*))
        (rdram-before-write dram (+ length 1)))
      (dotimes (k (ash (+ length 1) -3))
        (let ((m (+ bank (logand (+ mem (* 8 k)) #xFFF))) (d (+ dram (* 8 k))))
          (if (= to-rdram 1)
              (when (< d *rdram-size*)
                (mem-write 64 d (mem-read 64 m))
                (rsp-code-write d)
                (build-case (:n64-gfx-check (sp-dma-written d (mem-read 64 m))) (t nil)))
              (mem-write 64 m (if (< d *rdram-size*) (mem-read 64 d) 0)))))
      (when (and (= to-rdram 1) (< dram *rdram-size*))
        (rdram-dma-hidden-write dram (+ length 1)))
      (setq mem (logand (+ mem length 1) #xFFF) dram (+ dram length 1 skip)))
    (setq *sp-mem-addr* (logior (logand *sp-mem-addr* #x1000) mem)
          *sp-dram-addr* (logand dram #x00FFFFF8))
    (if (= to-rdram 1)
        (setq *sp-wr-len* (logior (ash skip 20) #xFF8)
              *sp-rdram-writes* (wrap 32 (+ *sp-rdram-writes* 1)))
        (setq *sp-rd-len* (logior (ash skip 20) #xFF8)))
    ;; LLE: 2-deep SP DMA queue timing (SP_DMA_BUSY and SP_DMA_FULL; no commercial game requires busy polling timing)
    (build-case (:hle nil) (t (sp-dma-enqueue (* count (+ length 1))))))
  nil)

(defun sp-started ()
  "the CPU, or the RSP itself, cleared the halt"
  ;; one that runs in windows begins its window from *NOW* rather than halted idle time
  (when (and (rsp-windowed-p) (not (rsp-side-p))) (rsp-from-now))
  ;; a task the HLE does takes its place
  (build-case (:n64-gfx (when (/= *rsp-hle* 1) (rsp-hle-start)))
              (t nil))
  nil)
