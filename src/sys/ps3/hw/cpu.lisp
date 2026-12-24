;;;; cpu.lisp - the PPU's two threads: their accesses through translation to the real map, interrupts, the run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PowerPC guest with its 64-bit operating environment (src/isa/ppc,
;;;; the model cellhv), interpreted. The hooks the description leaves to a
;;;; machine, defined again here: the bus (bus.lisp: every load, store and
;;;; fetch at an effective address), which translates through the running
;;;; thread's state (ppc64-translate: [PPCISA] Book III 4.4 real mode, 4.5
;;;; the SLB and the page table) to a real address of mem.lisp; and the
;;;; page table's own reads and writes, at real addresses.
;;;;
;;;; The two threads share the PPU ([PPCISA] Book III 1.7: each thread has
;;;; its own registers, PIR 0 and 1). They run in turn, +SLICE+ ticks each,
;;;; one instruction a tick; the time base counts at +TB-HZ+ from the ticks.
;;;; A thread starts at the system reset vector (boot.lisp) only when the
;;;; run enables it: thread 0 at the start; thread 1 when LV1 starts it
;;;; *(how LV1 starts the second thread is not described yet: CTRL[TE]
;;;; ([CBEPH], unverified); until then it waits, and the run says so)*.
;;;; The decrementer and the hypervisor decrementer are the description's
;;;; (it counts them from the time base); their interrupts are taken here
;;;; before an instruction, when the description delivers them.

(in-package :sys.ps3.hw)

(defconstant +cpu-go+ 0)
(defconstant +cpu-stop+ 1)

(declaim (type (simple-array ppu (2)) *threads*)
         (type (simple-array u8 (2)) *running*) (type u32 *now* *faults* *intrs*))
(define-tls *now*)
(defparameter *threads* (make-array 2 :element-type 'ppu :initial-contents (list (make-ppu) (make-ppu))))
(defparameter *now* 0)                    ; the thread that runs now: the bus translates through its state
(defparameter *running* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *faults* 0)
(defparameter *intrs* 0)

;;; ---- the time base -------------------------------------------------------------------------------

;; the PPU's time base from the run's ticks and the ticks the running thread has used of its slice
;; (src/isa/ppc reads it through ppu-timebase). The time base advances while a thread runs ([PPCISA]
;; Book II 4.2), so a thread that reads it in a loop sees it move within a slice: LV1 4.84 rearms a
;; timer from the time base, and with one value for a whole slice its 10 ms sleep never ended
(declaim (type u64 *slice-i*))
(define-tls *slice-i*)
(defparameter *slice-i* 0)                   ; the ticks the running thread has used of its slice

(defun ppu-timebase ()
  (floor (* (+ *ticks* *slice-i*) (floor +tb-hz+ 100000)) (floor +ppu-hz+ 100000)))

;;; ---- the bus ----------------------------------------------------------------------------------------

(defconstant +no-pa+ #xFFFFFFFFFFFFFFFF)

(defun data-pa (ea store)
  "the real address of a load's (STORE 0) or a store's (1) effective address EA, or +NO-PA+ with the
   interrupt the translation raised left in the thread's state"
  (declare (type u64 ea) (type u32 store))
  (let ((pa (ppc64-translate (aref *threads* *now*) ea (if (= store 1) +acc-store+ +acc-load+))))
    (declare (type u64 pa))
    (if (= pa +ppc64-fault+) +no-pa+ pa)))

;;; BY HAND (#1259): the CPU's accesses, each through the MMU and then on HW-REAL's map. Wanted: :translate of DEFBUSMAP
;;; for an address of 64 bits, told whether it is a load or a store, with an access that crosses a page translated once
;;; for each page and made only if both answer.
(defun bus-read-cross (a sz)
  "big-endian read of SZ (2, 4, 8) bytes at EA A that crosses a 4 KiB page boundary; translates both pages"
  (declare (type u64 a) (type u32 sz))
  (let ((pa0 (data-pa a 0)))
    (declare (type u64 pa0))
    (if (= pa0 +no-pa+)
        0
        (let ((pa1 (data-pa (wrap 64 (+ a (- sz 1))) 0)))
          (declare (type u64 pa1))
          (if (= pa1 +no-pa+)
              0
              (let* ((n0 (- 4096 (logand a #xFFF)))
                     (n1 (- sz n0))
                     (p1 (logand pa1 #xFFFFFFFFFFFFF000))
                     (v 0))
                (declare (type u32 n0 n1) (type u64 p1 v))
                (dotimes (i n0) (setq v (logior (ash v 8) (phys-read (+ pa0 i) 1))))
                (dotimes (j n1) (setq v (logior (ash v 8) (phys-read (+ p1 j) 1))))
                v))))))

(defun bus-write-cross (a sz v)
  "big-endian write of SZ (2, 4, 8) bytes of V at EA A that crosses a 4 KiB page boundary; checks both pages first"
  (declare (type u64 a v) (type u32 sz))
  (let ((pa0 (data-pa a 1)))
    (declare (type u64 pa0))
    (unless (= pa0 +no-pa+)
      (let ((pa1 (data-pa (wrap 64 (+ a (- sz 1))) 1)))
        (declare (type u64 pa1))
        (unless (= pa1 +no-pa+)
          (let* ((n0 (- 4096 (logand a #xFFF)))
                 (n1 (- sz n0))
                 (p1 (logand pa1 #xFFFFFFFFFFFFF000)))
            (declare (type u32 n0 n1) (type u64 p1))
            (dotimes (i n0) (phys-write (+ pa0 i) 1 (ldb (byte 8 (* 8 (- sz 1 i))) v)))
            (dotimes (j n1) (phys-write (+ p1 j) 1 (ldb (byte 8 (* 8 (- n1 1 j))) v))))))))
  nil)

(defun ppc-bus-read8 (a) (declare (type u64 a)) (let ((pa (data-pa a 0))) (if (= pa +no-pa+) 0 (phys-read pa 1))))
(defun ppc-bus-read16 (a)
  (declare (type u64 a))
  (if (<= (logand a #xFFF) #xFFE)
      (let ((pa (data-pa a 0))) (if (= pa +no-pa+) 0 (phys-read pa 2)))
      (bus-read-cross a 2)))
(defun ppc-bus-read32 (a)
  (declare (type u64 a))
  (if (<= (logand a #xFFF) #xFFC)
      (let ((pa (data-pa a 0))) (if (= pa +no-pa+) 0 (phys-read pa 4)))
      (bus-read-cross a 4)))
(defun ppc-bus-read64 (a)
  (declare (type u64 a))
  (if (<= (logand a #xFFF) #xFF8)
      (let ((pa (data-pa a 0))) (if (= pa +no-pa+) 0 (phys-read pa 8)))
      (bus-read-cross a 8)))
(defun ppc-bus-write8 (a v)
  (declare (type u64 a) (type u8 v))
  (let ((pa (data-pa a 1))) (unless (= pa +no-pa+) (phys-write pa 1 v))))
(defun ppc-bus-write16 (a v)
  (declare (type u64 a) (type u16 v))
  (if (<= (logand a #xFFF) #xFFE)
      (let ((pa (data-pa a 1))) (unless (= pa +no-pa+) (phys-write pa 2 v)))
      (bus-write-cross a 2 v)))
(defun ppc-bus-write32 (a v)
  (declare (type u64 a) (type u32 v))
  (if (<= (logand a #xFFF) #xFFC)
      (let ((pa (data-pa a 1))) (unless (= pa +no-pa+) (phys-write pa 4 v)))
      (bus-write-cross a 4 v)))
(defun ppc-bus-write64 (a v)
  (declare (type u64 a) (type u64 v))
  (if (<= (logand a #xFFF) #xFF8)
      (let ((pa (data-pa a 1))) (unless (= pa +no-pa+) (phys-write pa 8 v)))
      (bus-write-cross a 8 v)))
(defun ppc-bus-read128 (a)
  (declare (type u64 a))
  (if (<= (logand a #xFFF) #xFF0)
      (let ((pa (data-pa a 0)))
        (declare (type u64 pa))
        (if (= pa +no-pa+) 0
            (logior (wrap 128 (ash (wrap 64 (phys-read pa 8)) 64))
                    (wrap 64 (phys-read (+ pa 8) 8)))))
      (let ((hi (wrap 64 (ppc-bus-read64 a))))
        (declare (type u64 hi))
        (if (/= (ppu-exc (aref *threads* *now*)) 0) 0
            (logior (wrap 128 (ash hi 64))
                    (wrap 64 (ppc-bus-read64 (wrap 64 (+ a 8)))))))))
(defun ppc-bus-write128 (a v)
  (declare (type u64 a) (type (unsigned-byte 128) v))
  (if (<= (logand a #xFFF) #xFF0)
      (let ((pa (data-pa a 1)))
        (unless (= pa +no-pa+)
          (phys-write pa 8 (ldb (byte 64 64) v))
          (phys-write (+ pa 8) 8 (ldb (byte 64 0) v))))
      (when (and (/= (data-pa a 1) +no-pa+) (/= (data-pa (wrap 64 (+ a 15)) 1) +no-pa+))
        (ppc-bus-write64 a (ldb (byte 64 64) v))
        (ppc-bus-write64 (wrap 64 (+ a 8)) (ldb (byte 64 0) v)))))
(defun ppc-bus-fetch32 (a)
  (declare (type u64 a))
  (let ((pa (ppc64-translate (aref *threads* *now*) a +acc-fetch+)))
    (declare (type u64 pa))
    (if (= pa +ppc64-fault+) 0 (phys-read pa 4))))

;; atomic compare-and-swap through the PPU's translation (for lwarx/stwcx. and ldarx/stdcx. under XSPE_THREADS_HOST)
(defun ppc-bus-cas32 (a old new)
  (declare (type u64 a) (type u32 old new))
  (let ((lim (if (= *lv1-active* 1) (+ +lv1-vram-pa+ +lv1-vram-size+) +xdr-size+)))
    (declare (type u64 lim))
    (if (<= (logand a #xFFF) #xFFC)
        (let ((pa (data-pa a 1)))
          (declare (type u64 pa))
          (if (= pa +no-pa+)
              0
              (if (and (< pa lim) (<= (+ pa 4) lim))
                  (let ((ok (host-wmem-cas32 pa (bswap 32 old) (bswap 32 new))))
                    (declare (type u8 ok))
                    (build-case (:interp nil) (t (when (= ok 1) (hw-code-stored pa 4))))
                    ok)
                  (with-hw-lock-u64
                    (if (= (wrap 32 (phys-read pa 4)) old)
                        (progn (phys-write pa 4 new) 1)
                        0)))))
        (with-hw-lock-u64
          (let ((cur (wrap 32 (bus-read-cross a 4))))
            (declare (type u32 cur))
            (if (and (= (ppu-exc (aref *threads* *now*)) 0) (= cur old))
                (progn (bus-write-cross a 4 new)
                       (if (= (ppu-exc (aref *threads* *now*)) 0) 1 0))
                0))))))

(defun ppc-bus-cas64 (a old new)
  (declare (type u64 a old new))
  (let ((lim (if (= *lv1-active* 1) (+ +lv1-vram-pa+ +lv1-vram-size+) +xdr-size+)))
    (declare (type u64 lim))
    (if (<= (logand a #xFFF) #xFF8)
        (let ((pa (data-pa a 1)))
          (declare (type u64 pa))
          (if (= pa +no-pa+)
              0
              (if (and (< pa lim) (<= (+ pa 8) lim))
                  (let ((ok (host-wmem-cas64 pa (bswap 64 old) (bswap 64 new))))
                    (declare (type u8 ok))
                    (build-case (:interp nil) (t (when (= ok 1) (hw-code-stored pa 8))))
                    ok)
                  (with-hw-lock-u64
                    (if (= (phys-read pa 8) old)
                        (progn (phys-write pa 8 new) 1)
                        0)))))
        (with-hw-lock-u64
          (let ((cur (bus-read-cross a 8)))
            (declare (type u64 cur))
            (if (and (= (ppu-exc (aref *threads* *now*)) 0) (= cur old))
                (progn (bus-write-cross a 8 new)
                       (if (= (ppu-exc (aref *threads* *now*)) 0) 1 0))
                0))))))

;; the page table's accesses, at real addresses (src/isa/ppc's hooks)
(defun ppc64-phys-read64 (pa) (declare (type u64 pa)) (phys-read pa 8))
(defun ppc64-phys-write64 (pa v) (declare (type u64 pa v)) (phys-write pa 8 v) nil)
(defun ppc64-phys-cas64 (pa old new)
  (declare (type u64 pa old new))
  (if (and (/= *smp-on* 0) (<= (+ pa 8) +xdr-size+))
      (host-wmem-cas64 pa (bswap 64 old) (bswap 64 new))
      (phys-write pa 8 new))
  nil)

;; what the two threads owe each other when each has a host thread (isa.ppc's hooks)
(defun ppc-fence () (hw-fence) nil)
;; A store into a line with a block's mark ends its thread's run, and the thread stops the other and drops the blocks
;; before its next instruction (src/rec/ppc.lisp, REC-HW-CHECK-DIRTY), so isync has nothing to do.
;; icbi: a store that found its line without a block's mark may have passed the other thread, which marked the line and
;; read the old word for its block in that moment. By the program's icbi the mark is there to see
(defun ppc-icbi (cpu ea)
  (declare (type ppu cpu) (type u64 ea))
  (when (/= *smp-on* 0)
    (let* ((e (ppu-exc cpu)) (s (ppu-fault-srr1 cpu)) (dar (aref (ppu-spr cpu) isa.ppc::+spr-dar+))
           (dsisr (aref (ppu-spr cpu) isa.ppc::+spr-dsisr+)) (pa (ppc64-translate cpu ea +acc-load+)))
      (declare (type u64 s dar dsisr pa))
      (setf (ppu-exc cpu) e (ppu-fault-srr1 cpu) s
            (aref (ppu-spr cpu) isa.ppc::+spr-dar+) dar (aref (ppu-spr cpu) isa.ppc::+spr-dsisr+) dsisr)
      (when (< pa +xdr-size+)
        (hw-fence)
        (build-case (:interp nil) (t (hw-code-stored (logand pa #xFFFFFFFFFFFFFF80) 128))))))
  nil)

;; a suspended thread resumed ([CBEHB] 10.8.2): a system reset interrupt at 0x100 (Table 9-4, 9-39): SRR0 the
;; instruction it would have run next, SRR1 its MSR with the reason in bits 42:44 (LSB-0 21:19), HV set, RI
;; cleared as for any interrupt; its CTRL[TE] set. The reasons (Table 10-8): 5 a CTRL write, 4 an external
;; interrupt (TSCR[WEXT]), 3 a decrementer (TSCR[WDEC0], [WDEC1])
(defconstant +resume-ctrl+ 5)
(defconstant +resume-external+ 4)
(defconstant +resume-decrementer+ 3)

(declaim (type u32 *resumes*))
(defparameter *resumes* 0)                   ; the times a suspended thread resumed

(declaim (type u32 *ctrl-writes*))
(defparameter *ctrl-writes* 0)               ; the CTRL writes, the first named

(defun thread-resume (k reason)
  (declare (type u32 k reason))
  (let ((c (aref *threads* k)))
    (when (<= *resumes* 8)
      (say 2 "ps3: thread " (udec k) " resumes (reason " (udec reason) ") from " (hex (ppu-pc c) 16)))
    (setq *resumes* (+ *resumes* 1))
    (isa.ppc::ppc64-deliver c #x100 (ppu-pc c) (ash reason 19) isa.ppc::+msr-intr-clear+ 1 0)
    (dotimes (j +threads+)
      (let ((cj (aref *threads* j)))
        (setf (aref (ppu-spr cj) 152) (logior (aref (ppu-spr cj) 152) (ash 1 (- 23 k))))))
    (setf (aref *running* k) 1))
  nil)

;; CTRL's thread enables ([CBEREG] 12.1.1 TE0 bit 8, TE1 bit 9; isa.ppc's ppu-ctrl-written): both threads' copies
;; made alike; a thread whose enable is set while it is suspended resumes (thread-resume, reason 5); one whose
;; enable is cleared is suspended
(defun ppu-ctrl-written (cpu v)
  (declare (type ppu cpu) (type u32 v) (ignore cpu))
  (with-hw-lock
    (setq *ctrl-writes* (+ *ctrl-writes* 1))
    (when (<= *ctrl-writes* 16)
      (say 2 "ps3: thread " (udec *now*) " writes CTRL " (hex v 8) " at " (hex *pc-now* 8)))
    (dotimes (k +threads+)
      (let ((c (aref *threads* k)) (on (ldb (byte 1 (- 23 k)) v)))
        (setf (aref (ppu-spr c) 152) v)
        (if (and (= on 1) (= (aref *running* k) 0))
            (thread-resume k +resume-ctrl+)
            (setf (aref *running* k) on)))))
  nil)

;; a suspended thread's wake events (10.8.2.1): an external interrupt exception with TSCR[WEXT] (manual bit 11),
;; a decrementer exception of its own with TSCR[WDEC0] or [WDEC1] (bits 9, 10); TSCR is 32 bits, shared
(defun thread-wake (k)
  (declare (type u32 k))
  (let* ((c (aref *threads* k)) (tscr (aref (ppu-spr c) isa.ppc::+spr-tscr+)))
    (declare (type u64 tscr))
    (cond ((and (logbitp 20 tscr) (= (iic-signal k) 1)) (thread-resume k +resume-external+))
          ((and (logbitp (- 22 k) tscr) (= (isa.ppc::ppc64-dec-pending c) 1)) (thread-resume k +resume-decrementer+))
          (t nil)))
  nil)

;; the SPRs one register for both threads ([CBEREG] Table 12-1, "Duplicated for Multithreading" No; isa.ppc's
;; ppu-shared-spr-written): the other thread's copy made alike. LPCR is partly per thread (MER, RMI and HDICE
;; are kept by each thread: 12.1.4), so only its shared bits are copied. HDEC's start point and the time base's
;; offset (TBL, TBU writes) are kept in the ppu struct, so they are copied too
(defun ppu-shared-spr-written (cpu n v)
  (declare (type ppu cpu) (type (unsigned-byte 10) n) (type u64 v))
  (with-hw-lock
    (dotimes (k +threads+)
      (let ((c (aref *threads* k)))
        (unless (eq c cpu)
          (cond ((= n isa.ppc::+spr-lpcr+)
                 (setf (aref (ppu-spr c) n)
                       (logior (logand (aref (ppu-spr c) n) isa.ppc::+lpcr-thread+) (logand v isa.ppc::+lpcr-shared+))
                       (ppu-mmu-gen c) (wrap 64 (+ (ppu-mmu-gen c) 1))
                       (ppu-kern-gen c) (wrap 64 (+ (ppu-kern-gen c) 1))))
                ((= n isa.ppc::+spr-hdec+)
                 (setf (aref (ppu-spr c) n) v (ppu-hdec-tb c) (ppu-hdec-tb cpu)
                       (ppu-hdec-due c) (ppu-hdec-due cpu)))
                ((or (= n isa.ppc::+spr-tbl-w+) (= n isa.ppc::+spr-tbu-w+))
                 (setf (ppu-tbo c) (ppu-tbo cpu)))
                (t (setf (aref (ppu-spr c) n) v)
                   (when (= n isa.ppc::+spr-sdr1+) (isa.ppc::ppc64-tlb-flush c))
                   (when (or (= n isa.ppc::+spr-rmor+) (= n isa.ppc::+spr-hrmor+))
                     (setf (ppu-mmu-gen c) (wrap 64 (+ (ppu-mmu-gen c) 1))
                           (ppu-kern-gen c) (wrap 64 (+ (ppu-kern-gen c) 1)))))))))
    (when (or (= n isa.ppc::+spr-lpcr+) (= n isa.ppc::+spr-sdr1+) (= n isa.ppc::+spr-rmor+) (= n isa.ppc::+spr-hrmor+))
      (setq *hw-flush-due* 1)))
  nil)

;; the TLB is one for both threads (isa.ppc's ppu-tlb-invalidated)
(defun ppu-tlb-invalidated (cpu)
  (declare (type ppu cpu) (ignore cpu))
  (with-hw-lock
    (dotimes (k +threads+) (isa.ppc::ppc64-tlb-flush (aref *threads* k))))
  (setq *hw-flush-due* 1)
  nil)

;; TSRR: the other thread's SPR N (isa.ppc's ppu-other-spr)
(defun ppu-other-spr (cpu n)
  (declare (type ppu cpu) (type (unsigned-byte 10) n))
  (with-hw-lock-u64
    (dotimes (k +threads+ 0)
      (let ((c (aref *threads* k)))
        (unless (eq c cpu) (return (aref (ppu-spr c) n)))))))

;;; ---- the threads ----------------------------------------------------------------------------------

(defun thread-reset (cpu pir)
  "a thread as the system reset interrupt leaves it ([PPCISA] Book III 5.5.1): at 0x100 in hypervisor real
   mode (or supervisor real mode in an OtherOS LPAR when *lv1-active* is 1), PIR PIR"
  (declare (type ppu cpu) (type u32 pir))
  (if (= *lv1-active* 1)
      (setf (ppu-msr cpu) #x8000000000000000       ; SF only: 64-bit supervisor non-HV real mode
            (aref (ppu-spr cpu) isa.ppc::+spr-lpcr+) (logior (ash 4 26) (ash 1 3) (ash 1 2)) ; RMLS=4 (256M), LPES0|LPES1
            (aref (ppu-spr cpu) isa.ppc::+spr-rmor+) 0
            (aref (ppu-spr cpu) isa.ppc::+spr-hrmor+) 0
            (aref (ppu-spr cpu) 152) #x00C00000     ; CTRL: TE0 | TE1
            (aref (ppu-spr cpu) +spr-pir+) pir
            (ppu-pc cpu) #x100 (ppu-npc cpu) #x104)
      (setf (ppu-msr cpu) #x9000000000000000       ; SF and HV: 64-bit hypervisor state, real mode, EE clear
            (aref (ppu-spr cpu) isa.ppc::+spr-hrmor+) 0
            (aref (ppu-spr cpu) +spr-pir+) pir
            (ppu-pc cpu) #x100 (ppu-npc cpu) #x104))
  (setf (ppu-dec-tb cpu) 0 (ppu-hdec-tb cpu) 0 (ppu-dec-due cpu) 1 (ppu-hdec-due cpu) 1)
  nil)

(declaim (type u64 *hv-exits*))
(defparameter *hv-exits* 0)                  ; the times a thread left hypervisor state

(defun cpu-reset ()
  (dotimes (k +threads+)
    (thread-reset (aref *threads* k) k)
    (setf (aref *running* k) (if (= *lv1-active* 1) 1 0)))
  (setq *resumes* 0 *hv-exits* 0)
  (setf (aref *running* 0) 1)
  (setq *now* 0 *faults* 0 *intrs* 0)
  nil)

(defun say-cpu ()
  (dotimes (k +threads+)
    (let ((c (aref *threads* k)))
      (say 0 "ps3: thread " (udec k) " running " (udec (aref *running* k)) " pc " (hex (ppu-pc c) 16)
           " msr " (hex (ppu-msr c) 16) " lr " (hex (ppu-lr c) 16) " ctr " (hex (ppu-ctr c) 16))
      ;; the partition registers and the interrupt save registers
      (say 0 "ps3:   lpcr " (hex (aref (ppu-spr c) isa.ppc::+spr-lpcr+) 16) " lpidr " (hex (aref (ppu-spr c) isa.ppc::+spr-lpidr+) 8)
           " rmor " (hex (aref (ppu-spr c) isa.ppc::+spr-rmor+) 16) " hrmor " (hex (aref (ppu-spr c) isa.ppc::+spr-hrmor+) 16))
      (say 0 "ps3:   srr0 " (hex (aref (ppu-spr c) isa.ppc::+spr-srr0+) 16) " srr1 " (hex (aref (ppu-spr c) isa.ppc::+spr-srr1+) 16)
           " hsrr0 " (hex (aref (ppu-spr c) isa.ppc::+spr-hsrr0+) 16) " hsrr1 " (hex (aref (ppu-spr c) isa.ppc::+spr-hsrr1+) 16))
      (say-gprs c 0)))
  nil)

(defun say-gprs (c lvl)
  "thread C's 32 GPRs, four to a line, at log level LVL"
  (declare (type ppu c) (type u32 lvl))
  (dotimes (r 8)
    (say lvl "ps3:   r" (udec (* r 4)) " " (hex (aref (ppu-gpr c) (* r 4)) 16) " " (hex (aref (ppu-gpr c) (+ (* r 4) 1)) 16)
         " " (hex (aref (ppu-gpr c) (+ (* r 4) 2)) 16) " " (hex (aref (ppu-gpr c) (+ (* r 4) 3)) 16)))
  nil)

(declaim (type u32 *ux-path* *ux-calls*))
(defparameter *ux-path* 0)                   ; a staged copy of an open's path
(defparameter *ux-calls* 0)

(defun translated-byte (c ea)
  "the byte at EA through thread C's data translation, or 0 when the load would fault; the pending exception kept"
  (declare (type ppu c) (type u64 ea))
  (let* ((e (ppu-exc c)) (pa (isa.ppc::ppc64-translate c ea isa.ppc::+acc-load+)))
    (declare (type u64 pa))
    (setf (ppu-exc c) e)
    (if (= pa isa.ppc::+ppc64-fault+) 0 (phys-read pa 1))))

(defun say-ux-call (k c)
  "an LV1 process's system call (sc in problem state with MSR[HV]): its number (r11) and r3 to r5, an open's path
   ([PSDEVHV] \"UX System call table\": 7 open, 8 close, 9 read, 10 write, 15 brk, 28 and 29 map and unmap pages);
   the first 256 at --log 2"
  (declare (type u32 k) (type ppu c))
  (setq *ux-calls* (+ *ux-calls* 1))
  (when (<= *ux-calls* 256)
    (say 2 "ps3: thread " (udec k) " process call " (udec (aref (ppu-gpr c) 11)) " at " (hex (ppu-pc c) 8) " r3 "
         (hex (aref (ppu-gpr c) 3) 16) " r4 " (hex (aref (ppu-gpr c) 4) 16) " r5 " (hex (aref (ppu-gpr c) 5) 16))
    (when (= (aref (ppu-gpr c) 11) 7)
      (when (= *ux-path* 0) (setq *ux-path* (stage-alloc 64)))
      (let ((n 0))
        (declare (type u32 n))
        (loop
          (let ((b (translated-byte c (+ (aref (ppu-gpr c) 3) n))))
            (declare (type u32 b))
            (when (or (= b 0) (>= n 63)) (return))
            (mem-write 8 (+ *ux-path* n) b)
            (setq n (+ n 1))))
        (say 2 "ps3:   open's path: " (text *ux-path* n)))))
  nil)

(defun translated-insn (c)
  "the instruction at thread C's PC read through its translation, or FFFFFFFF when the fetch would fault; the
   pending exception kept"
  (declare (type ppu c))
  (let* ((e (ppu-exc c)) (pa (isa.ppc::ppc64-translate c (ppu-pc c) isa.ppc::+acc-fetch+)))
    (declare (type u64 pa))
    (setf (ppu-exc c) e)
    (if (= pa isa.ppc::+ppc64-fault+) #xFFFFFFFF (phys-read pa 4))))

(defun hw-code-block-p (c ea)
  "physical XDR address of an instruction fetch at EA for thread C without raising a fault, or +ppc64-fault+"
  (declare (type ppu c) (type u64 ea))
  (let* ((e (ppu-exc c))
         (pa (isa.ppc::ppc64-translate c ea isa.ppc::+acc-fetch+))
         (lim (if (= *lv1-active* 1) +lv1-ram-total+ +xdr-size+)))
    (declare (type u64 pa lim))
    (setf (ppu-exc c) e)
    (if (and (/= pa isa.ppc::+ppc64-fault+) (< pa lim) (<= (+ pa 4) lim))
        pa
        isa.ppc::+ppc64-fault+)))

;; Recompiler and SMP hooks (src/rec/ppc.lisp and main.lisp redefine them)
(declaim (notinline hw-cpu-block hw-cpu-block-say hw-smp-wanted-p hw-rec-sync-dirty))
(defun hw-cpu-block (k c left)
  (declare (type u32 k) (type ppu c) (type u64 left) (ignore k c left))
  0)
(defun hw-cpu-block-say () nil)
(defun hw-smp-wanted-p () nil)
(defun hw-rec-sync-dirty () nil)

;;; ---- non-deterministic 2-thread host SMP (when XSPE_THREADS_HOST is on and --deterministic is off) ---

(declaim (type u8 *smp-started* *smp-done* *smp-stop-req*)
         (type (simple-array u8 (2)) *smp-parked*)
         (type (simple-array u64 (2)) *smp-insns-t*)
         (type (simple-array u32 (2)) *smp-faults-t* *smp-intrs-t*)
         (type u64 *smp-epoch* *smp-slice-n*)
         (type u32 *smp-rc*))
(defparameter *smp-started* 0)
(defparameter *smp-done* 1)
(defparameter *smp-stop-req* 0)
(defparameter *smp-parked* (make-array 2 :element-type 'u8 :initial-contents '(0 1)))
(defparameter *smp-insns-t* (make-array 2 :element-type 'u64 :initial-element 0))
(defparameter *smp-faults-t* (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *smp-intrs-t* (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *smp-epoch* 0)
(defparameter *smp-slice-n* 0)
(defparameter *smp-rc* +cpu-go+)

(defun hw-smp-check-stop (k)
  "if the other host thread requested stop-the-world (rec-reset / dirty unlink), park thread K until resumed"
  (declare (type u32 k))
  (when (and (/= *smp-on* 0) (/= *smp-stop-req* 0))
    (let ((me-who (if (= k 0) 256 1))
          (other-who (if (= k 0) 1 256)))
      (declare (type u32 me-who other-who))
      (host-sched-lock)
      (setf (aref *smp-parked* k) 1)
      (host-sched-signal other-who)
      (loop
        (when (= *smp-stop-req* 0) (return))
        (host-sched-wait me-who 0))
      (setf (aref *smp-parked* k) 0)
      (host-sched-unlock)))
  nil)

(defun hw-smp-stop-world ()
  "park the other host thread out of JIT code before a code-cache reset or dirty-page unlink"
  (when (/= *smp-on* 0)
    (let* ((me (if (= (host-sched-self) 1) 1 0))
           (other (- 1 me))
           (me-who (if (= me 0) 256 1))
           (other-who (if (= other 0) 256 1)))
      (declare (type u32 me other me-who other-who))
      (host-sched-lock)
      ;; if the other thread already requested stop-the-world, yield to it first so neither deadlocks
      (loop
        (when (= *smp-stop-req* 0) (return))
        (setf (aref *smp-parked* me) 1)
        (host-sched-signal other-who)
        (host-sched-wait me-who 0)
        (setf (aref *smp-parked* me) 0))
      (setq *smp-stop-req* 1)
      ;; at its next link, not at its slice's end
      (hw-fence)
      (hw-kick other)
      (setf (aref *smp-parked* me) 1)
      (host-sched-signal other-who)
      (loop
        (when (= (aref *smp-parked* other) 1) (return))
        (host-sched-wait me-who 0))
      (host-sched-unlock)))
  nil)

(defun hw-smp-resume-world ()
  "release the other host thread after stop-the-world work finishes"
  (when (/= *smp-on* 0)
    (let ((me (if (= (host-sched-self) 1) 1 0)))
      (declare (type u32 me))
      (host-sched-lock)
      (setq *smp-stop-req* 0)
      (setf (aref *smp-parked* me) 0)
      (host-sched-broadcast)
      (host-sched-unlock)))
  nil)

(defun tb-to-tick (due)
  "smallest PPU tick T such that (ppu-timebase T) >= DUE (exact inverse of floor(T * 798 / 32000))"
  (declare (type u64 due))
  (floor (+ (* due 16000) 398) 399))

(defun hw-step (k c)
  "one instruction of thread K by the interpreter"
  (declare (type u32 k) (type ppu c))
  (hw-run-move k)
  (isa.ppc::ppu-step c)
  (hw-run-move k)
  nil)

(defun thread-run (k n)
  "N instructions of thread K, or fewer when it stops on an exception it cannot take -> +CPU-GO+ or +CPU-STOP+"
  (declare (type u32 k) (type u64 n))
  (let* ((c (aref *threads* k)) (i 0) (t-intrs 0) (t-faults 0)
         (dec-due-tb (ppu-dec-due c)) (dec-tick (tb-to-tick dec-due-tb))
         (hdec-due-tb (ppu-hdec-due c)) (hdec-tick (tb-to-tick hdec-due-tb)))
    (declare (type u64 i dec-due-tb dec-tick hdec-due-tb hdec-tick) (type u32 t-intrs t-faults))
    (setq *now* k)
    (let ((rc (loop
                ;; the last instruction flushed both threads' translations (tlbie, a hypercall): the next one runs when
                ;; the other thread is done with the old ones
                (when (/= *hw-flush-due* 0) (hw-flush-wait k))
                (when (>= i n) (return +cpu-go+))
                (setq *slice-i* i)
                ;; refresh precomputed PPU-tick deadlines only when mtspr DEC/HDEC changed the timebase deadline
                (unless (= (ppu-dec-due c) dec-due-tb)
                  (setq dec-due-tb (ppu-dec-due c) dec-tick (tb-to-tick dec-due-tb)))
                (unless (= (ppu-hdec-due c) hdec-due-tb)
                  (setq hdec-due-tb (ppu-hdec-due c) hdec-tick (tb-to-tick hdec-due-tb)))
                ;; the decrementers' interrupts before the instruction, checked via precomputed tick deadlines
                ;; (hypervisor decrementer first: [PPCISA] Book III 5.8)
                (let* ((now (+ *ticks* i))
                       (left (- n i))
                       (lim1 (if (< now hdec-tick) (min left (- hdec-tick now)) left))
                       (budget (if (< now dec-tick) (min lim1 (- dec-tick now)) lim1))
                       (taken t-intrs))
                  (declare (type u64 now left lim1 budget) (type u32 taken))
                  (when (and (>= now hdec-tick) (= (ppc-interrupt c #x980) 1)) (setq t-intrs (+ t-intrs 1)))
                  (when (and (>= now dec-tick) (= (ppc-interrupt c #x900) 1)) (setq t-intrs (+ t-intrs 1)))
                  ;; the IIC's external interrupt signal (iic.lisp), or LV1's IRQ state bitmap when *lv1-active* = 1
                  (when (and (= (if (= *lv1-active* 1) (lv1-irq-pending k) (iic-signal k)) 1) (= (ppc-interrupt c #x500) 1))
                    (setq t-intrs (+ t-intrs 1)))
                  ;; one that was delivered may still be there and enabled (the hypervisor decrementer's in problem
                  ;; state): it is looked at again before the next instruction, not after a run of blocks
                  (unless (= t-intrs taken) (setq budget 1))
                  (setq *pc-now* (ppu-pc c))
                  (let* ((hv (ldb (byte 1 60) (ppu-msr c)))
                         (ran (build-case (:interp (progn (hw-step k c) 1))
                                          (t (let ((r (hw-cpu-block k c budget)))
                                               (declare (type u32 r))
                                               (if (> r 0) r (progn (hw-step k c) 1)))))))
                    (declare (type u32 ran))
                    ;; a thread that leaves hypervisor state: the first few named, for the partitions' bring-up
                    (when (and (= hv 1) (= (ldb (byte 1 60) (ppu-msr c)) 0))
                      (with-hw-lock
                        (setq *hv-exits* (+ *hv-exits* 1))
                        (when (<= *hv-exits* 8)
                          (say 2 "ps3: thread " (udec k) " leaves hypervisor state at " (hex *pc-now* 8) " (insn "
                               (hex (phys-read *pc-now* 4) 8) ") for " (hex (ppu-pc c) 16) " msr " (hex (ppu-msr c) 16)))))
                    (setq i (+ i ran) *slice-i* i)
                    ;; a sample every 2^24 instructions (a run may pass the multiple; *INSNS* moves after the slice) at
                    ;; --log 3: where the threads run when nothing else is said
                    (let ((at (+ *insns* i)))
                      (declare (type u64 at))
                      (when (/= (ash at -24) (ash (- at ran) -24))
                        (with-hw-lock
                          (say 3 "ps3: sample: thread " (udec k) " pc " (hex (ppu-pc c) 16) " lr " (hex (ppu-lr c) 16)
                               " msr " (hex (ppu-msr c) 16)))))))
                ;; a thread that suspended itself (CTRL[TE], [CBEREG] 12.1.1) runs no further: its SRR0 on resume is the
                ;; instruction after its mtctrl
                (when (= (aref *running* k) 0) (return +cpu-go+))
                (unless (= (ppu-exc c) 0)
                  (if (and (= *lv1-active* 1) (= (ppu-exc c) isa.ppc::+exc-hcall+))
                      (let ((stop 0) (paused 0))
                        (declare (type u8 stop paused))
                        (with-hw-lock
                          (lv1-hcall k c)
                          (setq stop *lv1-halted* paused (aref *lv1-paused* k)))
                        (when (= stop 1) (return +cpu-stop+))
                        (when (= paused 1) (return +cpu-go+)))
                      (progn
                        (setq t-faults (+ t-faults 1))
                        (with-hw-lock
                          (when (and (= (ppu-exc c) isa.ppc::+exc-syscall+) (logbitp 14 (ppu-msr c)) (logbitp 60 (ppu-msr c)))
                            (say-ux-call k c))
                          (when (<= (+ *faults* t-faults) 32)
                            ;; the instruction is read at a real address only in real mode (MSR[IR] clear)
                            (if (logbitp 5 (ppu-msr c))
                                (progn
                                  (say 2 "ps3: thread " (udec k) " exception " (udec (ppu-exc c)) " at " (hex (ppu-pc c) 16) " msr "
                                       (hex (ppu-msr c) 16) " (translated) insn " (hex (translated-insn c) 8) " dar "
                                       (hex (aref (ppu-spr c) isa.ppc::+spr-dar+) 16) " dsisr " (hex (aref (ppu-spr c) isa.ppc::+spr-dsisr+) 8)
                                       " lr " (hex (ppu-lr c) 16))
                                  (when (<= (+ *faults* t-faults) 8) (say-gprs c 2)))
                                (progn
                                  (say 2 "ps3: thread " (udec k) " exception " (udec (ppu-exc c)) " at " (hex (ppu-pc c) 16) " msr "
                                       (hex (ppu-msr c) 16) " insn " (hex (phys-read (ppu-pc c) 4) 8) " lr " (hex (ppu-lr c) 8))
                                  ;; the callers: the 64-bit ELF ABI's back chain (the word at the stack pointer) and each frame's
                                  ;; saved LR at +16, in real mode only
                                  (let ((sp (aref (ppu-gpr c) 1)))
                                    (declare (type u64 sp))
                                    (dotimes (f 4)
                                      (when (and (> sp 0) (< sp (- +xdr-size+ 24)))
                                        (setq sp (phys-read sp 8))
                                        (when (and (> sp 0) (< sp (- +xdr-size+ 24)))
                                          (say 2 "ps3:   called from " (hex (phys-read (+ sp 16) 8) 8))))))))))
                        (ppc-take-exception c)
                        (unless (= (ppu-exc c) 0)
                          (with-hw-lock
                            (say 0 "ps3: thread " (udec k) " stops at " (hex (ppu-pc c) 16)
                                 ": an exception the description cannot take (code " (udec (ppu-exc c)) ")"))
                          (return +cpu-stop+))))))))
      (declare (type u32 rc))
      (setf (aref *smp-insns-t* k) (+ (aref *smp-insns-t* k) i)
            (aref *smp-faults-t* k) (+ (aref *smp-faults-t* k) t-faults)
            (aref *smp-intrs-t* k) (+ (aref *smp-intrs-t* k) t-intrs))
      rc)))

(defun hw-flush-counts ()
  (dotimes (k +threads+)
    (setq *insns* (+ *insns* (aref *smp-insns-t* k))
          *faults* (+ *faults* (aref *smp-faults-t* k))
          *intrs* (+ *intrs* (aref *smp-intrs-t* k)))
    (setf (aref *smp-insns-t* k) 0
          (aref *smp-faults-t* k) 0
          (aref *smp-intrs-t* k) 0))
  nil)

(define-entry hw-sched-thread "sched_thread" (slot)
  "host worker thread for PPU thread 1 in non-deterministic SMP mode"
  (declare (type u32 slot) (ignore slot))
  (let ((seen 0))
    (declare (type u64 seen))
    (loop
      (let ((n 0))
        (declare (type u64 n))
        (host-sched-lock)
        (setf (aref *smp-parked* 1) 1)
        (loop
          (when (and (/= *smp-epoch* seen) (= *smp-stop-req* 0)) (return))
          (host-sched-wait 1 0))
        (setq seen *smp-epoch* n *smp-slice-n*)
        (setf (aref *smp-parked* 1) 0)
        (host-sched-unlock)
        (let ((rc (thread-run 1 n)))
          (declare (type u32 rc))
          (host-sched-lock)
          (setq *smp-rc* rc *smp-done* 1)
          (setf (aref *smp-parked* 1) 1)
          (host-sched-signal 256)
          (host-sched-unlock))))))

(defun cpu-run-smp (until)
  "non-deterministic 2-thread host SMP run loop: runs PPU threads 0 and 1 in parallel on 2 host threads
   whenever both are runnable; falls back to single-threaded execution with zero barrier cost when one pauses"
  (declare (type u64 until))
  (when (= *smp-started* 0)
    (if (= (host-sched-start 1) 0)
        (setq *smp-started* 1 *smp-on* 1)
        (return-from cpu-run-smp (cpu-run-det until))))
  (loop
    (when (>= *ticks* until) (return +cpu-go+))
    (let ((n (min +smp-slice+ (- until *ticks*))))
      (declare (type u64 n))
      (dotimes (k +threads+)
        (setq *slice-i* 0)
        (when (= *lv1-active* 1) (lv1-check-wake k (aref *threads* k)))
        (when (and (= *lv1-active* 0) (= (aref *running* k) 0)) (thread-wake k)))
      (let ((r0 (if (and (= (aref *running* 0) 1) (or (= *lv1-active* 0) (= (aref *lv1-paused* 0) 0))) 1 0))
            (r1 (if (and (= (aref *running* 1) 1) (or (= *lv1-active* 0) (= (aref *lv1-paused* 1) 0))) 1 0))
            (rc0 +cpu-go+) (rc1 +cpu-go+))
        (declare (type u8 r0 r1) (type u32 rc0 rc1))
        ;; Worker 1 is parked at the slice barrier here: drop/unlink any dirty code pages safely without stop-world
        (hw-rec-sync-dirty)
        (cond
          ((and (= r0 1) (= r1 1))
           (host-sched-lock)
           (setq *smp-slice-n* n *smp-done* 0 *smp-rc* +cpu-go+ *smp-epoch* (+ *smp-epoch* 1))
           (host-sched-signal 1)
           (host-sched-unlock)
           (setq rc0 (thread-run 0 n))
           (host-sched-lock)
           (setf (aref *smp-parked* 0) 1)
           (when (/= *smp-stop-req* 0) (host-sched-signal 1))
           (loop
             (when (and (= *smp-done* 1) (= *smp-stop-req* 0)) (return))
             (host-sched-wait 256 0))
           (setf (aref *smp-parked* 0) 0)
           (setq rc1 *smp-rc*)
           (host-sched-unlock))
          ((= r0 1) (setq rc0 (thread-run 0 n)))
          ((= r1 1) (setq rc1 (thread-run 1 n))))
        (hw-flush-counts)
        (when (or (= rc0 +cpu-stop+) (= rc1 +cpu-stop+))
          (say-cpu)
          (return-from cpu-run-smp +cpu-stop+)))
      (setq *ticks* (+ *ticks* n) *slice-i* 0)
      (if (= *lv1-active* 1) (lv1-tick) (isolate-tick)))))

(defun cpu-run-det (until)
  "deterministic round-robin loop: each thread runs +SLICE+ ticks in turn -> +CPU-GO+ or +CPU-STOP+"
  (declare (type u64 until))
  (loop
    (when (>= *ticks* until) (return +cpu-go+))
    (let ((n (min +slice+ (- until *ticks*))))
      (declare (type u64 n))
      (dotimes (k +threads+)
        (setq *slice-i* 0)
        (when (= *lv1-active* 1) (lv1-check-wake k (aref *threads* k)))
        (when (and (= *lv1-active* 0) (= (aref *running* k) 0)) (thread-wake k))
        (when (and (= (aref *running* k) 1) (or (= *lv1-active* 0) (= (aref *lv1-paused* k) 0)))
          (let ((rc (thread-run k n)))
            (declare (type u32 rc))
            (hw-flush-counts)
            (when (= rc +cpu-stop+)
              (say-cpu)
              (return-from cpu-run-det +cpu-stop+)))))
      (setq *ticks* (+ *ticks* n) *slice-i* 0)
      (if (= *lv1-active* 1) (lv1-tick) (isolate-tick)))))

(defun cpu-run (until)
  "the threads to *TICKS* UNTIL -> +CPU-GO+ or +CPU-STOP+"
  (declare (type u64 until))
  (if (hw-smp-wanted-p)
      (cpu-run-smp until)
      (cpu-run-det until)))
