;;;; bpmp.lisp - the BPMP: an ARM7TDMI running the payload from IRAM, its every access on the T210's bus; the display shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The T210's boot and power processor is an ARM7TDMI ([HEKATE] runs on
;;;; it: its link script targets ARMv4T). src/isa/a32 with the model arm7tdmi
;;;; and the a32-bus switch: ARM-BUS-READ8 .. ARM-BUS-WRITE64 are defined
;;;; again here over the SoC's bus (SOC-READ, SOC-WRITE, src/sys/nx/soc), so
;;;; that IRAM, DRAM and every device window are what the CPU reaches. The
;;;; ARM7TDMI has no unaligned access on its bus: a halfword's or a word's
;;;; address drops its low bits here (an unaligned LDR's rotation is the
;;;; model's).
;;;;
;;;; The payload starts as RCM leaves it: the CPU at reset (Supervisor mode,
;;;; ARM state, IRQ and FIQ masked) with the pc at the payload, 4001_0000h.
;;;;
;;;; The CCPLEX (sys/nx/ccplex) runs beside it: an instruction of each of its
;;;; running cores for each of the BPMP's (CCPLEX-STEP); then one of the APE's
;;;; ADSP, a Cortex-A9 (sys/nx/adsp, ADSP-STEP), when it runs. The a32 bus is
;;;; the ADSP's (ADSP-READ-ANY, ADSP-WRITE-ANY) while *APE-MASTER* is 1.
;;;;
;;;; Time: the machine's microseconds (the TMR, the RTC, the display's
;;;; frames) follow the instructions run, +INSNS-PER-US+ to the microsecond:
;;;; not the BPMP's 408 MHz (its cycles are not modelled), a rate that keeps
;;;; a driver's waits short in instructions. A frame of the run loop is the
;;;; display's, 16 667 µs; at its end the DC's window A, if it shows a
;;;; picture, goes to the presenter turned as the console's panel is
;;;; mounted (BPMP-SHOW).
;;;;
;;;; An exception the payload raises (an undefined instruction, an SVC, an
;;;; abort) is taken through the vectors at 0: there is no boot ROM there,
;;;; so a payload that raises one stops the run, said with the registers.

(in-package :sys.nx.bpmp)

(defconstant +insns-per-us+ +bpmp-insns-per-us+)
(defconstant +frame-us+ 16667)

(declaim (type arm *bpmp*) (type u64 *bpmp-insns* *bpmp-next-frame* *bpmp-off-gen* *bpmp-wait-skips* *bpmp-wait-insns*)
         (type u32 *bpmp-stop* *bpmp-tick*) (type u8 *bpmp-off-valid* *bpmp-waits*))
(defparameter *bpmp* (make-arm))
(defparameter *bpmp-insns* 0)
(defparameter *bpmp-next-frame* +frame-us+)
(defparameter *bpmp-stop* 0)          ; 0 running, 1 a limit, 3 an exception
(defparameter *bpmp-tick* 0)          ; instructions since the last microsecond
(defparameter *bpmp-off-valid* 0)     ; 1 when CCPLEX was synced with all four cores off at *BPMP-OFF-GEN*
(defparameter *bpmp-off-gen* 0)
(defparameter *bpmp-waits* 0)         ; 1 when the last turn proved a wait loop
(defparameter *bpmp-wait-skips* 0)
(defparameter *bpmp-wait-insns* 0)

;;; ---- the bus ---------------------------------------------------------------------------------------

(defun arm-bus-read8 (a)
  (declare (type u32 a))
  (if (= *ape-master* 1) (adsp-read-any a 1) (soc-read a 1)))
(defun arm-bus-read16 (a)
  (declare (type u32 a))
  (if (= *ape-master* 1) (adsp-read-any a 2) (soc-read (logand a #xFFFFFFFE) 2)))
(defun arm-bus-read32 (a)
  (declare (type u32 a))
  (if (= *ape-master* 1) (adsp-read-any a 4) (soc-read (logand a #xFFFFFFFC) 4)))
(defun arm-bus-read64 (a)
  (declare (type u32 a))
  (if (= *ape-master* 1)
      (logior (adsp-read-any a 4) (ash (adsp-read-any (wrap 32 (+ a 4)) 4) 32))
      (let ((w (logand a #xFFFFFFFC)))
        (logior (soc-read w 4) (ash (soc-read (wrap 32 (+ w 4)) 4) 32)))))
(defun arm-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (if (= *ape-master* 1) (adsp-write-any a 1 v) (soc-write a 1 v))
  nil)
(defun arm-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (if (= *ape-master* 1) (adsp-write-any a 2 v) (soc-write (logand a #xFFFFFFFE) 2 v))
  nil)
(defun arm-bus-write32 (a v)
  (declare (type u32 a) (type u32 v))
  (if (= *ape-master* 1) (adsp-write-any a 4 v) (soc-write (logand a #xFFFFFFFC) 4 v))
  nil)
(defun arm-bus-write64 (a v)
  (declare (type u32 a) (type u64 v))
  (if (= *ape-master* 1)
      (progn (adsp-write-any a 4 (ldb (byte 32 0) v)) (adsp-write-any (wrap 32 (+ a 4)) 4 (ldb (byte 32 32) v)))
      (let ((w (logand a #xFFFFFFFC)))
        (soc-write w 4 (ldb (byte 32 0) v))
        (soc-write (wrap 32 (+ w 4)) 4 (ldb (byte 32 32) v))))
  nil)

;;; ---- reset and the run loop ------------------------------------------------------------------------

(defun bpmp-sync-lines ()
  "sync T210 LIC COP IRQ/FIQ lines into ARM7TDMI and wake FLOW_CTLR COP halt on pending interrupt (UNVERIFIED live boot);
   1 when the COP is still halted, else 0"
  (let ((c *bpmp*)
        (irq (lic-cop-irq-pending-p))
        (fiq (lic-cop-fiq-pending-p)))
    (setf (arm-irq-line c) irq
          (arm-fiq-line c) fiq)
    (if (and (= *flow-cop-halted* 1) (/= (logior irq fiq) 0))
        (progn (flow-cop-wake) 0)
        *flow-cop-halted*)))

(defun bpmp-reset (pc)
  "the CPU at reset, its pc at PC"
  (declare (type u32 pc))
  (let ((c *bpmp*))
    (arm-reset-of arm7tdmi c)
    (setf (arm-pc c) pc (arm-exc c) 0))
  (bpmp-sync-lines)
  (setq *bpmp-insns* 0 *bpmp-next-frame* +frame-us+ *bpmp-stop* 0 *bpmp-tick* 0
        *bpmp-off-valid* 0 *bpmp-off-gen* 0 *bpmp-waits* 0 *bpmp-wait-skips* 0 *bpmp-wait-insns* 0
        *soc-wait-hint* 0 core::*wait-pause* 0 core::*wait-pass* 0)
  (ccplex-reset)
  (adsp-power-reset)
  nil)

(defun bpmp-say-regs ()
  (let ((c *bpmp*))
    (host-write-string "bpmp:")
    (dotimes (i 15) (host-write-string " r") (host-write-udec i) (host-write-string "=") (host-write-hex (aref (arm-r c) i) 8))
    (host-write-string " cpsr=") (host-write-hex (arm-cpsr c) 8)
    (host-newline)))

(defun bpmp-evp-dispatch (cpu vec-kind)
  "if T210 EVP_COP_*_VECTOR[VEC-KIND] is non-zero (or iROM is loaded, falling back to low vector VEC-KIND*4),
   wake from FLOW halt and vector CPU there (UNVERIFIED live boot)"
  (declare (type arm cpu) (type u32 vec-kind))
  (let* ((evp (evp-cop-vector vec-kind))
         (vec (if (/= evp 0) evp (if (= *soc-irom-loaded* 1) (ash vec-kind 2) 0))))
    (declare (type u32 evp vec))
    (if (or (/= evp 0) (= *soc-irom-loaded* 1))
        (progn
          (flow-cop-wake)
          (setf (arm-pc cpu) vec (arm-exc cpu) 0)
          1)
        0)))

(defun bpmp-handle-exception (cpu)
  "dispatch UND/SWI/PABT/DABT through T210 EVP_COP_*_VECTOR (or low vector when iROM is loaded); otherwise stop with diagnostics (UNVERIFIED live boot)"
  (declare (type arm cpu))
  (let* ((e (arm-exc cpu))
         (kind (cond ((= e +exc-illegal+) 1)
                     ((= e +exc-syscall+) 2)
                     ((= e +exc-breakpoint+) 3)
                     ((= e +exc-alignment+) 4)
                     (t 0))))
    (if (and (/= kind 0) (or (/= (evp-cop-vector kind) 0) (= *soc-irom-loaded* 1)))
        (progn
          (arm-take-exception-of arm7tdmi cpu)
          (bpmp-evp-dispatch cpu kind))
        (bpmp-stop-exception)))
  nil)

(defun bpmp-stop-exception ()
  (let* ((c *bpmp*) (pc (arm-pc c)) (e (arm-exc c)))
    (say 0 "bpmp: exception " (udec e) " (1 undefined, 2 unpredictable, 3 svc, 4 bkpt, 5 alignment) at "
         (hex pc 8) ": " (hex (if (logbitp 5 (arm-cpsr c)) (soc-read pc 2) (soc-read pc 4)) 8)
         " after " (udec *bpmp-insns*) " instructions")
    (bpmp-say-regs)
    (setq *bpmp-stop* 3))
  nil)

(defun bpmp-say-words (pc)
  "the 272 bytes up to 16 past PC, a word a line"
  (declare (type u32 pc))
  (let ((at (logand (- pc #x100) #xFFFFFFFC)))
    (say 0 "bpmp: the 272 bytes from " (hex at 8) ":")
    (dotimes (k 68) (say 0 "  " (hex (soc-read (+ at (* 4 k)) 4) 8))))
  nil)

(defparameter *bpmp-spset* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *bpmp-spset-n* 0)
(declaim (type (simple-array (unsigned-byte 32) (24)) *bpmp-spset*) (type u32 *bpmp-spset-n*))
(defparameter *bpmp-wild-said* 0)
(defparameter *bpmp-sp-said* 0)
(declaim (type (unsigned-byte 8) *bpmp-sp-said*))
(declaim (type (unsigned-byte 8) *bpmp-wild-said*))

(defun bpmp-say-reset ()
  "the whole machine is about to reset: what asked for it, PMC 840h (where the secure monitor leaves the
   reason of an error reboot, [AMS] pkg1_error_types.hpp), and where each processor stands"
  (say 0 "nx soc: the machine resets, source " (udec *soc-pmc-reset-src*)
       " (1 a watchdog, 3 PMC_CNTRL's MAIN_RST), at " (udec *soc-us*) " us; PMC 840h "
       (hex (dev-reg *pmc* #x840) 8) "; the BPMP at " (hex (arm-pc *bpmp*) 8))
  (dotimes (n +ccplex-cores+)
    (when (/= (soc-cpu-running n) 0) (ccplex-say-core n)))
  nil)

(defun bpmp-exec-insn (c)
  "execute one ARM7TDMI instruction on C with EVP IRQ/FIQ routing and stack/wild-jump reports"
  (declare (type arm c))
  (let ((from (arm-pc c))
        (sp0 (aref (arm-r c) 13))
        (fiq-take (and (= (arm-fiq-line c) 1) (= (logand (arm-cpsr c) #x40) 0)))
        (irq-take (and (= (arm-irq-line c) 1) (= (logand (arm-cpsr c) #x80) 0))))
    (arm-step-of arm7tdmi c)
    (cond ((and fiq-take (= (arm-pc c) #x1C)) (bpmp-evp-dispatch c 7))
          ((and (not fiq-take) irq-take (= (arm-pc c) #x18)) (bpmp-evp-dispatch c 6)))
    ;; the stack pointer set outright (moved over 4 KiB): the last 8 places, for the reports below
    (let ((sp1 (aref (arm-r c) 13)))
      (when (> (if (> sp1 sp0) (- sp1 sp0) (- sp0 sp1)) #x1000)
        (let ((k (logand *bpmp-spset-n* 7)))
          (setf (aref *bpmp-spset* (* 3 k)) from (aref *bpmp-spset* (+ (* 3 k) 1)) sp1
                (aref *bpmp-spset* (+ (* 3 k) 2)) (arm-cpsr c))
          (setq *bpmp-spset-n* (+ *bpmp-spset-n* 1)))))
    ;; the first fall to the boot ROM's low page from code that ran elsewhere: said once, with the
    ;; registers (a payload's wild jump; the BPMP's code lives in IRAM, DRAM or the boot ROM's high half)
    (when (and (= *bpmp-sp-said* 0) (< (aref (arm-r c) 13) #x40000000) (>= (aref (arm-r c) 13) #x3F000000))
      (setq *bpmp-sp-said* 1)
      (say 0 "bpmp: the stack below IRAM at " (hex from 8) " after " (udec *bpmp-insns*) " instructions")
      (bpmp-say-regs)
      (dotimes (j (min 8 *bpmp-spset-n*))
        (let ((k (* 3 (logand (- *bpmp-spset-n* 1 j) 7))))
          (say 0 "bpmp: sp set at " (hex (aref *bpmp-spset* k) 8) " to " (hex (aref *bpmp-spset* (+ k 1)) 8)
               " cpsr " (hex (aref *bpmp-spset* (+ k 2)) 8))))
      (say 0 "bpmp: the last device accesses:")
      (soc-say-accesses)
      (say 0 "bpmp: the stack's code addresses, from its top:")
      (let ((a #x40000FFC))
        (loop while (>= a #x40000000) do
          (let ((w (soc-read a 4)))
            (when (and (>= w #x40001000) (< w #x40040000) (logbitp 0 w)) (say 0 "  " (hex a 8) ": " (hex w 8))))
          (setq a (- a 4))))
      (bpmp-say-words from)
      (bpmp-say-words (aref (arm-r c) 14)))
    (when (and (= *bpmp-wild-said* 0) (= *soc-irom-loaded* 0) (< (arm-pc c) #x1000) (>= from #x1000))
      (setq *bpmp-wild-said* 1)
      (say 0 "bpmp: a jump from " (hex from 8) " to " (hex (arm-pc c) 8) " after " (udec *bpmp-insns*)
           " instructions")
      (bpmp-say-regs)
      (bpmp-say-words from)))
  nil)

(defun bpmp-step-one (limit)
  "one single step of the BPMP, CCPLEX, ADSP and SoC clock"
  (declare (type u64 limit))
  (let ((c *bpmp*))
    (when (= (bpmp-sync-lines) 0)
      (bpmp-exec-insn c))
    (ccplex-step)
    (adsp-step)
    (when (/= *soc-pmc-reset-req* 0)
      (bpmp-say-reset)
      (soc-pmc-reboot)
      (nx-cpu-direct-reset))
    (setq *bpmp-insns* (+ *bpmp-insns* 1) *bpmp-tick* (+ *bpmp-tick* 1))
    (when (>= *bpmp-tick* +insns-per-us+)
      (setq *bpmp-tick* 0)
      (soc-advance 1))
    (unless (= (arm-exc c) 0) (bpmp-handle-exception c))
    (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1)))
  nil)

;;; ---- waiting loops (core/waitturn.lisp): one turn run and proved, the others counted ---------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun bpmp-arm-expanded (isa form)
    "FORM with ISA.A32's own macros, FEATURE-CASE, INSN-PC, MODEL-VALUE and MODEL-HAS expanded for ISA,
     keeping BRANCH-TO (core/waitturn.lisp)"
    (let ((*isa-context* isa) (pkg (find-package :isa.a32)))
      (labels ((walk (x)
                 (cond ((or (atom x) (eq (car x) 'quote) (cdr (last x))) x)
                       ((member (car x) '(let let*))
                        (list* (car x)
                               (mapcar (lambda (b) (if (consp b) (list (first b) (walk (second b))) b))
                                       (second x))
                               (mapcar #'walk (cddr x))))
                       ((or (member (car x) '(feature-case insn-pc model-value model-has))
                            (and (symbolp (car x)) (eq (symbol-package (car x)) pkg)
                                 (not (eq (car x) 'branch-to)) (macro-function (car x))))
                        (walk (macroexpand-1 x)))
                       (t (mapcar #'walk x)))))
        (walk form))))
  (defun bpmp-a32-expanded (form) (bpmp-arm-expanded 'isa.a32::a32-arm7tdmi form))
  (defun bpmp-t16-expanded (form) (bpmp-arm-expanded 'isa.a32::t16-arm7tdmi form)))

;; ARM-EXCEPTION-RETURN appears in DP-WRITE for Rd=15 with S=1; BPMP-WAIT-INSN-OK-P rejects Rd=15 S=1
;; statically in A32 and BPMP-WAIT-STEP breaks on any CPSR.M change, so mode banks/SPSR never move.
(define-wait-insns bpmp-a32-waits-p isa.a32::a32-arm7tdmi :files (gpr cpsr)
  :decode isa.a32::a32-word-decode-arm7tdmi :expand bpmp-a32-expanded
  :calls (isa.a32::arm-exception-return))
(define-wait-insns bpmp-t16-waits-p isa.a32::t16-arm7tdmi :files (gpr cpsr)
  :decode isa.a32::t16-decode-arm7tdmi :expand bpmp-t16-expanded
  :calls (isa.a32::arm-exception-return))

(defun bpmp-wait-fetch (cpu)
  "instruction at CPU's pc from IRAM or DRAM without bus side effects; #xFFFFFFFF elsewhere"
  (declare (type arm cpu))
  (if (logbitp 5 (arm-cpsr cpu))
      (soc-ram-fetch-half (arm-pc cpu))
      (soc-ram-fetch-word (arm-pc cpu))))

(defun bpmp-wait-insn-ok-p (word)
  (declare (type u32 word))
  (if (= word #xFFFFFFFF)
      0
      (if (logbitp 5 (arm-cpsr *bpmp*))
          (bpmp-t16-waits-p word)
          (if (and (= (ldb (byte 2 26) word) 0)
                   (= (ldb (byte 4 12) word) 15)
                   (= (ldb (byte 1 20) word) 1))
              0
              (bpmp-a32-waits-p word)))))

(defun bpmp-wait-step (cpu)
  "one ARM7TDMI step inside a wait-turn proof, advancing *BPMP-INSNS*, *BPMP-TICK* and SOC-ADVANCE"
  (declare (type arm cpu))
  (let ((mode0 (logand (arm-cpsr cpu) 31))
        (spset0 *bpmp-spset-n*)
        (sp0 *bpmp-sp-said*)
        (wild0 *bpmp-wild-said*))
    (declare (type u32 mode0 spset0) (type u8 sp0 wild0))
    (bpmp-exec-insn cpu)
    (when (or (/= (logand (arm-cpsr cpu) 31) mode0)
              (/= *bpmp-spset-n* spset0)
              (/= *bpmp-sp-said* sp0)
              (/= *bpmp-wild-said* wild0))
      (setq *wait-broken* 1))
    (setq *bpmp-insns* (+ *bpmp-insns* 1) *bpmp-tick* (+ *bpmp-tick* 1))
    (when (>= *bpmp-tick* +insns-per-us+)
      (setq *bpmp-tick* 0)
      (soc-advance 1)))
  nil)

(defun bpmp-wait-stop-p (cpu)
  (declare (type arm cpu))
  (or (/= (arm-exc cpu) 0) (/= *soc-pmc-reset-req* 0) (/= *flow-cop-halted* 0)
      (/= (lic-cop-irq-pending-p) 0) (/= (lic-cop-fiq-pending-p) 0)))

(define-wait-turn bpmp-wait-turn (cpu arm) isa.a32::a32-arm7tdmi :files (gpr cpsr)
  :slots ((arm-npc cpu))
  :pc (arm-pc cpu) :fetch (bpmp-wait-fetch cpu) :insns bpmp-wait-insn-ok-p
  :step (bpmp-wait-step cpu) :stop (bpmp-wait-stop-p cpu)
  :most 64 :clock (+ (* *soc-us* +insns-per-us+) *bpmp-tick*) :cpi 1)

(declaim (inline bpmp-ccplex-off-p bpmp-ccplex-all-quiet-p bpmp-ccplex-events))
(defun bpmp-ccplex-core-off-p (n)
  (declare (type u32 n))
  (and (= (soc-cpu-running n) 0)
       (or (= (isa.a64:a64-wait (aref *ccplex* n)) 0)
           (not (logbitp 0 (dev-reg *flow* (if (= n 0) #x08 (+ #x10 (* n 8)))))))))

(defun bpmp-ccplex-off-p ()
  "1 when all four CCPLEX cores are powered off / held in reset with no FLOW halt/powergate or CSR wait action;
   not while CCPLEX-STEP has yet to see one off (*CCPLEX-ON*): that is what starts it from its reset the next time"
  (if (and (= *ccplex-on* 0) (= *flow-cpu-halted* 0) (= *flow-cpu-pwrgated* 0)
           (bpmp-ccplex-core-off-p 0) (bpmp-ccplex-core-off-p 1)
           (bpmp-ccplex-core-off-p 2) (bpmp-ccplex-core-off-p 3))
      1 0))

(defun bpmp-ccplex-core-quiet-p (n)
  (declare (type u32 n))
  (let ((c (aref *ccplex* n)))
    (or (= (soc-cpu-running n) 0)
        (and (/= (isa.a64:a64-wait c) 0) (= (isa.a64:a64-warm-req c) 0))
        (/= (isa.a64:a64-exc c) 0))))

(defun bpmp-ccplex-all-quiet-p ()
  (if (and (bpmp-ccplex-core-quiet-p 0) (bpmp-ccplex-core-quiet-p 1)
           (bpmp-ccplex-core-quiet-p 2) (bpmp-ccplex-core-quiet-p 3))
      1 0))

(defun bpmp-ccplex-events ()
  (logior (isa.a64:a64-event (aref *ccplex* 0))
          (ash (isa.a64:a64-event (aref *ccplex* 1)) 1)
          (ash (isa.a64:a64-event (aref *ccplex* 2)) 2)
          (ash (isa.a64:a64-event (aref *ccplex* 3)) 3)))

(defun bpmp-run-halted (limit)
  "fast path while BPMP is FLOW-halted with no pending COP IRQ/FIQ, no pending exception/reset, and quiet ADSP:
   - all four CCPLEX cores off and synced: jump straight to the next SoC event, frame or limit;
   - all four CCPLEX cores quiet (WFI/WFE/off): prove one step quiet and skip the rest of the microsecond;
   - CCPLEX active: tight inner loop of CCPLEX-STEP up to the microsecond boundary, leaving on *SOC-HALT-GEN*."
  (declare (type u64 limit))
  (let ((c *bpmp*)
        (rem (- +insns-per-us+ *bpmp-tick*)))
    (declare (type u32 rem))
    (setf (arm-irq-line c) 0 (arm-fiq-line c) 0)
    (when (/= limit 0)
      (let ((left (- limit *bpmp-insns*)))
        (declare (type u64 left))
        (when (< left rem) (setq rem (wrap 32 left)))))
    ;; Case 1: all four CCPLEX cores off and synced -> skip whole microseconds up to next SoC event, or finish tick
    (when (and (= *bpmp-off-valid* 1) (= *bpmp-off-gen* *soc-halt-gen*) (= (bpmp-ccplex-off-p) 1))
      (when (= *bpmp-tick* 0)
        (let ((max-us (- *bpmp-next-frame* *soc-us*)))
          (declare (type u64 max-us))
          (when (/= limit 0)
            (let ((lim-us (floor (- limit *bpmp-insns*) +insns-per-us+)))
              (declare (type u64 lim-us))
              (when (< lim-us max-us) (setq max-us lim-us))))
          (when (> max-us 0)
            (let ((skip-us (soc-next-event-us max-us)))
              (declare (type u64 skip-us))
              (when (> skip-us 0)
                (setq *bpmp-insns* (+ *bpmp-insns* (* skip-us +insns-per-us+)))
                (soc-advance skip-us)
                (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1))
                (return-from bpmp-run-halted nil))))))
      ;; Partial microsecond or an event fires on the next microsecond: skip remaining ticks of this 1 us
      (setq *bpmp-insns* (+ *bpmp-insns* rem)
            *bpmp-tick* (+ *bpmp-tick* rem))
      (when (>= *bpmp-tick* +insns-per-us+)
        (setq *bpmp-tick* 0)
        (soc-advance 1))
      (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1))
      (return-from bpmp-run-halted nil))
    ;; Case 2: all four CCPLEX cores quiet (WFI/WFE/off) -> run one step to confirm and skip rest of the microsecond
    (when (and (> rem 1) (= (bpmp-ccplex-all-quiet-p) 1))
      (let ((cgen (soc-counter-gen))
            (tgen (isa.a64:a64-timer-gen))
            (touch *soc-touch-gen*)
            (hgen *soc-halt-gen*)
            (irqo (dev.irq.gic:gic-irq-out *gic*))
            (fiqo (dev.irq.gic:gic-fiq-out *gic*))
            (ev (bpmp-ccplex-events))
            (i0 (aref *ccplex-insns* 0)) (i1 (aref *ccplex-insns* 1))
            (i2 (aref *ccplex-insns* 2)) (i3 (aref *ccplex-insns* 3))
            (p0 (isa.a64:a64-pc (aref *ccplex* 0))) (p1 (isa.a64:a64-pc (aref *ccplex* 1)))
            (p2 (isa.a64:a64-pc (aref *ccplex* 2))) (p3 (isa.a64:a64-pc (aref *ccplex* 3))))
        (declare (type u64 cgen tgen touch hgen i0 i1 i2 i3 p0 p1 p2 p3) (type u32 irqo fiqo ev))
        (ccplex-step)
        (if (and (= *soc-halt-gen* hgen) (= *soc-touch-gen* touch)
                 (= (soc-counter-gen) cgen) (= (isa.a64:a64-timer-gen) tgen)
                 (= (dev.irq.gic:gic-irq-out *gic*) irqo) (= (dev.irq.gic:gic-fiq-out *gic*) fiqo)
                 (= (bpmp-ccplex-events) ev) (= (bpmp-ccplex-all-quiet-p) 1)
                 (= (isa.a64:a64-pc (aref *ccplex* 0)) p0) (= (isa.a64:a64-pc (aref *ccplex* 1)) p1)
                 (= (isa.a64:a64-pc (aref *ccplex* 2)) p2) (= (isa.a64:a64-pc (aref *ccplex* 3)) p3))
            (let ((skip (- rem 1)))
              (declare (type u32 skip))
              (when (= (bpmp-ccplex-off-p) 1)
                (setq *bpmp-off-valid* 1 *bpmp-off-gen* hgen))
              (unless (= (aref *ccplex-insns* 0) i0) (setf (aref *ccplex-insns* 0) (+ (aref *ccplex-insns* 0) skip)))
              (unless (= (aref *ccplex-insns* 1) i1) (setf (aref *ccplex-insns* 1) (+ (aref *ccplex-insns* 1) skip)))
              (unless (= (aref *ccplex-insns* 2) i2) (setf (aref *ccplex-insns* 2) (+ (aref *ccplex-insns* 2) skip)))
              (unless (= (aref *ccplex-insns* 3) i3) (setf (aref *ccplex-insns* 3) (+ (aref *ccplex-insns* 3) skip)))
              (setq *bpmp-insns* (+ *bpmp-insns* rem)
                    *bpmp-tick* (+ *bpmp-tick* rem))
              (when (>= *bpmp-tick* +insns-per-us+)
                (setq *bpmp-tick* 0)
                (soc-advance 1))
              (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1))
              (return-from bpmp-run-halted nil))
            (progn
              (unless (= *soc-halt-gen* hgen)
                (adsp-step)
                (when (/= *soc-pmc-reset-req* 0)
                  (bpmp-say-reset)
                  (soc-pmc-reboot)
                  (nx-cpu-direct-reset)))
              (setq *bpmp-insns* (+ *bpmp-insns* 1)
                    *bpmp-tick* (+ *bpmp-tick* 1))
              (when (>= *bpmp-tick* +insns-per-us+)
                (setq *bpmp-tick* 0)
                (soc-advance 1))
              (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1))
              (return-from bpmp-run-halted nil)))))
    ;; Case 3: CCPLEX active -> tight inner loop for up to REM ticks, breaking on any *SOC-HALT-GEN* change
    (let ((hgen *soc-halt-gen*)
          (ran 0))
      (declare (type u64 hgen) (type u32 ran))
      (loop while (< ran rem) do
        (ccplex-step)
        (setq ran (+ ran 1))
        (unless (= *soc-halt-gen* hgen)
          (adsp-step)
          (when (/= *soc-pmc-reset-req* 0)
            (bpmp-say-reset)
            (soc-pmc-reboot)
            (nx-cpu-direct-reset)
            (setq ran 1))
          (return)))
      (setq *bpmp-insns* (+ *bpmp-insns* ran)
            *bpmp-tick* (+ *bpmp-tick* ran))
      (when (>= *bpmp-tick* +insns-per-us+)
        (setq *bpmp-tick* 0)
        (soc-advance 1))
      (when (and (/= limit 0) (>= *bpmp-insns* limit))
        (setq *bpmp-stop* 1))))
  nil)

(defun bpmp-run-active (limit)
  "fast path while BPMP executes with all four CCPLEX cores off and synced, quiet ADSP, and no pending
   COP IRQ/FIQ, exception or reset: prove wait loops via BPMP-WAIT-TURN (DEFINE-WAIT-QUIET) and otherwise
   run a tight stretch up to the microsecond boundary, leaving immediately on *SOC-HALT-GEN*, exception, or hint."
  (declare (type u64 limit))
  (let ((c *bpmp*))
    (setf (arm-irq-line c) 0 (arm-fiq-line c) 0)
    ;; Try a wait-turn proof when continuing a wait or hinted by a quiet register read
    (when (or (= *bpmp-waits* 1)
              (and (= *soc-wait-hint* 1)
                   (progn (setq *soc-wait-hint* 0) (wait-worth-p))))
      (setq *soc-wait-hint* 0)
      (let* ((to-frame (- *bpmp-next-frame* *soc-us*))
             (ev-us (soc-next-event-us to-frame))
             ;; up to the event, and never past the display's own frame, which a restart parts from the BPMP's
             (to-display (if (> *soc-next-frame* *soc-us*) (- *soc-next-frame* *soc-us*) 1))
             (max-adv-us (min to-frame to-display (+ ev-us 1)))
             (bud64 (- (* max-adv-us +insns-per-us+) *bpmp-tick*)))
        (declare (type u64 to-frame ev-us to-display max-adv-us bud64))
        (when (/= limit 0)
          (let ((left (- limit *bpmp-insns*)))
            (declare (type u64 left))
            (when (< left bud64) (setq bud64 left))))
        (when (> bud64 #x7FFFFFFF) (setq bud64 #x7FFFFFFF))
        (let ((budget (wrap 32 bud64)))
          (declare (type u32 budget))
          (when (>= budget 2)
            (let ((ran (bpmp-wait-turn c budget)))
              (declare (type u32 ran))
              (when (> ran 0)
                (if (> *wait-counted* 0)
                    (let* ((tot (+ (the u64 *bpmp-tick*) *wait-counted*))
                           (adv-us (floor tot +insns-per-us+))
                           (rem-tick (mod tot +insns-per-us+)))
                      (declare (type u64 tot adv-us) (type u32 rem-tick))
                      (setq *bpmp-insns* (+ *bpmp-insns* *wait-counted*)
                            *bpmp-tick* rem-tick
                            *bpmp-waits* 1
                            *bpmp-wait-skips* (+ *bpmp-wait-skips* 1)
                            *bpmp-wait-insns* (+ *bpmp-wait-insns* *wait-counted*))
                      (when (> adv-us 0) (soc-advance adv-us)))
                    (setq *bpmp-waits* 0))
                (unless (= (arm-exc c) 0) (bpmp-handle-exception c))
                (when (and (/= limit 0) (>= *bpmp-insns* limit)) (setq *bpmp-stop* 1))
                (return-from bpmp-run-active nil))
              (setq *bpmp-waits* 0))))))
    ;; Tight active stretch for up to REM ticks until the microsecond boundary or LIMIT
    (let ((rem (- +insns-per-us+ *bpmp-tick*))
          (hgen *soc-halt-gen*)
          (ran 0))
      (declare (type u32 rem ran) (type u64 hgen))
      (when (/= limit 0)
        (let ((left (- limit *bpmp-insns*)))
          (declare (type u64 left))
          (when (< left rem) (setq rem (wrap 32 left)))))
      (loop while (< ran rem) do
        (bpmp-exec-insn c)
        (setq *bpmp-insns* (+ *bpmp-insns* 1)
              *bpmp-tick* (+ *bpmp-tick* 1)
              ran (+ ran 1))
        (unless (= *soc-halt-gen* hgen)
          (ccplex-step)
          (adsp-step)
          (when (/= *soc-pmc-reset-req* 0)
            (bpmp-say-reset)
            (soc-pmc-reboot)
            (nx-cpu-direct-reset)
            (setq *bpmp-insns* 1 *bpmp-tick* 1))
          (return))
        (when (or (/= (arm-exc c) 0) (= *soc-wait-hint* 1))
          (return)))
      (when (>= *bpmp-tick* +insns-per-us+)
        (setq *bpmp-tick* 0)
        (soc-advance 1))
      (unless (= (arm-exc c) 0) (bpmp-handle-exception c))
      (when (and (/= limit 0) (>= *bpmp-insns* limit))
        (setq *bpmp-stop* 1))))
  nil)

(defun bpmp-run-frame (limit)
  "the BPMP until the display's frame ends (16 667 µs of the machine's time), LIMIT instructions in all
   (0: none) or an exception -> 1 when the frame ended"
  (declare (type u64 limit))
  (let ((c *bpmp*))
    (loop while (and (= *bpmp-stop* 0) (< *soc-us* *bpmp-next-frame*)) do
      (cond
        ((and (= *flow-cop-halted* 1)
              (= (lic-cop-irq-pending-p) 0)
              (= (lic-cop-fiq-pending-p) 0)
              (= (arm-exc c) 0)
              (= *soc-pmc-reset-req* 0)
              (= (adsp-quiet-p) 1)
              (< *bpmp-tick* +insns-per-us+)
              (or (= limit 0) (< *bpmp-insns* limit)))
         (bpmp-run-halted limit))
        ((and (= *flow-cop-halted* 0)
              (= (lic-cop-irq-pending-p) 0)
              (= (lic-cop-fiq-pending-p) 0)
              (= (arm-exc c) 0)
              (= *soc-pmc-reset-req* 0)
              (= (adsp-quiet-p) 1)
              (= *bpmp-off-valid* 1)
              (= *bpmp-off-gen* *soc-halt-gen*)
              (= (bpmp-ccplex-off-p) 1)
              (< *bpmp-tick* +insns-per-us+)
              (or (= limit 0) (< *bpmp-insns* limit)))
         (bpmp-run-active limit))
        (t
         (bpmp-step-one limit)
         (when (and (= *bpmp-stop* 0) (= (bpmp-ccplex-off-p) 1))
           (setq *bpmp-off-valid* 1 *bpmp-off-gen* *soc-halt-gen*))))))
  (if (>= *soc-us* *bpmp-next-frame*)
      (progn (setq *bpmp-next-frame* (+ *bpmp-next-frame* +frame-us+)) (bpmp-show) 1)
      0))

;;; ---- the display -----------------------------------------------------------------------------------

(defun bpmp-show ()
  "the DC's window A to the presenter as the console shows it: the 720 x 1280 panel is mounted on its side,
   so the picture turns a quarter clockwise, 1280 x 720; black while it shows nothing"
  (let ((d *dc*))
    (if (and (fb-shown-p d) (= (present:present-picture (fb-height d) (fb-width d)) 1))
        (let ((bpp (if (= (fb-format d) +fb-rgb565+) 2 4)) (w (fb-height d)) (h (fb-width d)))
          ;; the picture's (X, Y) is the window's (Y, height - 1 - X)
          (dotimes (y h)
            (dotimes (x w)
              (present:present-picture-put (+ (* y w) x)
                (logior #xFF000000 (tdc-fetch d *mc* (+ (* (- w 1 x) (fb-stride d)) (* y bpp)))))))
          (present:present-show))
        (present:present-show-black)))
  nil)

(defun bpmp-say-summary ()
  (say 0 "bpmp: instructions " (udec *bpmp-insns*) ", machine time " (udec (floor *soc-us* 1000)) " ms, pc "
       (hex (arm-pc *bpmp*) 8) ", display frames " (udec (fb-frames *dc*)) ", unmapped accesses "
       (udec *soc-unmapped*) ", the last at " (hex *soc-last-unmapped* 8)
       "; the last device register read " (hex *soc-last-read* 8))
  (if (fb-shown-p *dc*)
      (say 0 "bpmp: the display shows " (udec (fb-width *dc*)) " x " (udec (fb-height *dc*)) " at "
           (hex (fb-addr *dc*) 8) ", hash " (hex (tdc-hash *dc* *mc*) 8))
      (say 0 "bpmp: the display shows nothing"))
  (let ((card (sdhci-card *sdmmc1*)))
    (when (sd-present-p card)
      (say 0 "bpmp: the SD card: " (udec (floor (* 512 (sd-blocks card)) 1048576)) " MiB, "
           (udec (sd-written card)) " blocks written in its overlay"))))

;;; ---- the machine's boot-direct hooks (src/sys/nx/main.lisp) -----------------------------------------

(defun nx-cpu-direct-reset ()
  (bpmp-reset (if (= *soc-irom-loaded* 1) +irom+ #x40010000)))

(defun nx-run-direct (limit)
  "a frame of the BPMP -> 0 go on, 1 a limit reached, 3 an exception"
  (declare (type u64 limit))
  (bpmp-run-frame limit)
  *bpmp-stop*)

(defun nx-direct-insns () *bpmp-insns*)
(defun nx-direct-summary () (bpmp-say-summary) (ccplex-say-summary) (adsp-say-summary))
