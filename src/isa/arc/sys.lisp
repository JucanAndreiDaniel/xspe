;;;; sys.lisp - Synopsys ARCv2 / ARC Compact AUX register file, Timer 0 and privileged instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [ARCISA] ARCv2 / ARCompact Programmer's Reference:
;;;;   - AUX registers: STATUS (#x000), LP_START (#x002), LP_END (#x003), IDENTITY (#x004),
;;;;     PC (#x006), STATUS32 (#x00A), STATUS32_P0 (#x00B), AUX_IRQ_CTRL (#x00E),
;;;;     COUNT0 (#x021), CONTROL0 (#x022), LIMIT0 (#x023), INT_VECTOR_BASE (#x025),
;;;;     AUX_IRQ_ACT (#x043), ERET (#x400), ERBTA (#x401), ERSTATUS (#x402), ECR (#x403),
;;;;     EFA (#x404), TLBPD0 (#x405), TLBPD1 (#x406), TLBINDEX (#x407), TLBCOMMAND (#x408),
;;;;     PID (#x409), ICAUSE (#x40A), IRQ_SELECT (#x40B), IRQ_ENABLE (#x40C),
;;;;     IRQ_PRIORITY (#x40E), BTA (#x412).
;;;;   - Privileged instruction semantics: LR/SR, RTIE, TRAP_S/TRAP0, SWI, SLEEP,
;;;;     FLAG, KFLAG, CLRI, SETI, SYNC/DMB.

(in-package :isa.arc)

(defun arc-model-identity ()
  "Return the active model's IDENTITY AUX value."
  (with-isa (arc32)
    (model-value :identity)))

(defun arc-user-mode-p (cpu)
  "Return 1 if CPU is currently in User mode (STATUS32.U = bit 7), else 0."
  (declare (type arc cpu))
  (bit-at (arc-status cpu) 7))

;;; ---- AUX register file generated via macro ---------------------------------

(defmacro def-arc-aux-accessors (entries)
  "Generate ARC-AUX-READ and ARC-AUX-WRITE from ((addr read-form write-form) ...)."
  `(progn
     (defun arc-aux-read (cpu addr)
       "Read AUX register ADDR. Addresses >= 4096 raise :aux; privileged AUX in User mode raises :privileged."
       (declare (type arc cpu) (type (unsigned-byte 32) addr))
       (cond
         ((>= addr 4096) (with-isa (arc32) (raise :aux)) 0)
         ((and (= (arc-user-mode-p cpu) 1)
               (/= addr #x002) (/= addr #x003) (/= addr #x004)
               (/= addr #x006) (/= addr #x00A) (/= addr #x021))
          (with-isa (arc32) (raise :privileged)) 0)
         ,@(loop for e in entries
                 collect `((= addr ,(first e)) ,(second e)))
         (t (aref (arc-aux cpu) addr))))

     (defun arc-aux-write (cpu addr val)
       "Write AUX register ADDR. Privileged in User mode; PC and IDENTITY are read-only; >= 4096 raises :aux."
       (declare (type arc cpu) (type (unsigned-byte 32) addr val))
       (cond
         ((>= addr 4096) (with-isa (arc32) (raise :aux)) nil)
         ((and (= (arc-user-mode-p cpu) 1) (/= addr #x002) (/= addr #x003))
          (with-isa (arc32) (raise :privileged)) nil)
         ,@(loop for e in entries
                 collect `((= addr ,(first e)) ,(third e) nil))
         (t (setf (aref (arc-aux cpu) addr) val) nil)))))

(def-arc-aux-accessors
  ((#x000 (arc-status cpu)            (setf (arc-status cpu) val))
   (#x002 (arc-lp-start cpu)          (setf (arc-lp-start cpu) val))
   (#x003 (arc-lp-end cpu)            (setf (arc-lp-end cpu) val))
   (#x004 (arc-model-identity)        nil)
   (#x006 (arc-pc cpu)                nil)
   (#x00A (arc-status cpu)            (setf (arc-status cpu) val))
   (#x00B (arc-status32-p0 cpu)       (setf (arc-status32-p0 cpu) val))
   (#x00E (arc-aux-irq-ctrl cpu)      (setf (arc-aux-irq-ctrl cpu) val))
   (#x021 (arc-count0 cpu)            (setf (arc-count0 cpu) val))
   (#x022 (arc-control0 cpu)
          (progn
            ;; Writing bit 3 (IP) = 0 clears Timer 0 pending interrupt (vector 16)
            (when (= (logand val 8) 0)
              (setf (arc-irq-pending cpu) (logandc2 (arc-irq-pending cpu) (ash 1 16))))
            (setf (arc-control0 cpu) (logand val #x0F))))
   (#x023 (arc-limit0 cpu)            (setf (arc-limit0 cpu) val))
   (#x025 (arc-int-vec-base cpu)      (setf (arc-int-vec-base cpu) (logand val #xFFFFFC00)))
   (#x043 (arc-aux-irq-act cpu)       (setf (arc-aux-irq-act cpu) val))
   (#x400 (arc-eret cpu)              (setf (arc-eret cpu) val))
   (#x401 (arc-erbta cpu)             (setf (arc-erbta cpu) val))
   (#x402 (arc-erstatus cpu)          (setf (arc-erstatus cpu) val))
   (#x403 (arc-ecr cpu)               nil)
   (#x404 (arc-efa cpu)               (setf (arc-efa cpu) val))
   (#x405 (arc-tlbpd0 cpu)            (setf (arc-tlbpd0 cpu) val))
   (#x406 (arc-tlbpd1 cpu)            (setf (arc-tlbpd1 cpu) val))
   (#x407 (arc-tlbindex cpu)          (setf (arc-tlbindex cpu) val))
   (#x408 (arc-tlbcommand cpu)
          (progn
            (setf (arc-tlbcommand cpu) val)
            (arc-tlb-exec-cmd cpu val)))
   (#x409 (arc-pid cpu)               (setf (arc-pid cpu) val))
   (#x40A (arc-icause cpu)            nil)
   (#x40B (arc-irq-select cpu)        (setf (arc-irq-select cpu) (logand val #x3F)))
   (#x40C (let ((sel (logand (arc-irq-select cpu) #x3F)))
            (if (/= (logand (arc-irq-enable cpu) (wrap 64 (ash 1 sel))) 0) 1 0))
          (let ((sel (logand (arc-irq-select cpu) #x3F)))
            (if (/= (logand val 1) 0)
                (setf (arc-irq-enable cpu) (logior (arc-irq-enable cpu) (wrap 64 (ash 1 sel))))
                (setf (arc-irq-enable cpu) (logandc2 (arc-irq-enable cpu) (wrap 64 (ash 1 sel)))))))
   (#x40E (aref (arc-irq-prio cpu) (logand (arc-irq-select cpu) #x3F))
          (setf (aref (arc-irq-prio cpu) (logand (arc-irq-select cpu) #x3F)) (logand val #x0F)))
   (#x412 (arc-bta cpu)               (setf (arc-bta cpu) val))))

;;; ---- Processor Timer 0 (COUNT0 / CONTROL0 / LIMIT0) ------------------------

(defun arc-timer0-tick (cpu)
  "Advance Timer 0 counter by 1 tick; on COUNT0 == LIMIT0 wrap and assert IRQ 16 if CONTROL0.IE=1."
  (declare (type arc cpu))
  (let ((ctrl (arc-control0 cpu))
        (halted (= (bit-at (arc-status cpu) 0) 1)))
    (declare (type (unsigned-byte 32) ctrl))
    ;; Bit 1 (NH) stops timer when halted; bit 0 (IE) enables IRQ 16 on match
    (when (or (not halted) (= (logand ctrl 2) 0))
      (let* ((cnt (wrap 32 (+ (arc-count0 cpu) 1)))
             (lim (arc-limit0 cpu)))
        (declare (type (unsigned-byte 32) cnt lim))
        (if (= cnt lim)
            (progn
              (setf (arc-count0 cpu) 0
                    (arc-control0 cpu) (logior ctrl 8)) ; set IP bit 3
              (when (/= (logand ctrl 1) 0)
                (setf (arc-irq-pending cpu) (logior (arc-irq-pending cpu) (ash 1 16)))))
            (setf (arc-count0 cpu) cnt)))))
  0)

;;; ---- Privileged & system instruction helpers -------------------------------

(defun arc-do-flag (cpu val)
  "Execute FLAG val: in User mode update Z/N/C/V only; in Kernel mode update flags & control bits (preserving AE/DE/U)."
  (declare (type arc cpu) (type (unsigned-byte 32) val))
  (let ((old (arc-status cpu)))
    (declare (type (unsigned-byte 32) old))
    (if (= (arc-user-mode-p cpu) 1)
        (if (/= (logand val 1) 0)
            (with-isa (arc32) (raise :privileged))
            (setf (arc-status cpu) (logior (logand old (lognot #xF00)) (logand val #xF00))))
        ;; Kernel mode FLAG preserves AE(5), DE(6), U(7)
        (setf (arc-status cpu) (logior (logand old #x000000E0) (logand val #xFFFFFF1F)))))
  0)

(defun arc-do-kflag (cpu val)
  "Execute ARCv2 KFLAG val (Kernel-only write to STATUS32)."
  (declare (type arc cpu) (type (unsigned-byte 32) val))
  (if (= (arc-user-mode-p cpu) 1)
      (with-isa (arc32) (raise :privileged))
      (setf (arc-status cpu) val))
  0)

(defun arc-do-clri (cpu has-dst dst)
  "Execute ARCv2 CLRI [dst] (privileged): save {IE, E[3:0]} into DST and clear STATUS32.IE."
  (declare (type arc cpu) (type (unsigned-byte 8) has-dst dst))
  (if (= (arc-user-mode-p cpu) 1)
      (with-isa (arc32) (raise :privileged))
      (let* ((st (arc-status cpu))
             (saved (logior (ash (bit-at st 31) 4) (bit-field st 1 4))))
        (declare (type (unsigned-byte 32) st saved))
        (when (and (/= has-dst 0) (< dst 62))
          (setf (aref (arc-gpr cpu) dst) saved))
        (setf (arc-status cpu) (logand st #x7FFFFFFF))))
  0)

(defun arc-do-seti (cpu has-src val)
  "Execute ARCv2 SETI [src] (privileged): set IE=1 (no op) or IE=val[4], E[3:0]=val[3:0]."
  (declare (type arc cpu) (type (unsigned-byte 8) has-src) (type (unsigned-byte 32) val))
  (if (= (arc-user-mode-p cpu) 1)
      (with-isa (arc32) (raise :privileged))
      (let ((st (arc-status cpu)))
        (declare (type (unsigned-byte 32) st))
        (if (= has-src 0)
            (setf (arc-status cpu) (logior st #x80000000))
            (let ((ie (if (/= (logand val #x10) 0) #x80000000 0))
                  (e  (ash (logand val #x0F) 1)))
              (setf (arc-status cpu) (logior (logand st #x7FFFFFE1) ie e))))))
  0)

(defun arc-do-rtie (cpu)
  "Execute RTIE (privileged): return from Exception (when AE=1) or Interrupt (AUX_IRQ_ACT / ILINK)."
  (declare (type arc cpu))
  (if (= (arc-user-mode-p cpu) 1)
      (with-isa (arc32) (raise :privileged))
      (let ((st (arc-status cpu))
            (act (arc-aux-irq-act cpu)))
        (declare (type (unsigned-byte 32) st act))
        (cond
          ;; Returning from active exception (STATUS32.AE = bit 5)
          ((/= (bit-at st 5) 0)
           (let ((erst (arc-erstatus cpu))
                 (eret (arc-eret cpu))
                 (erbta (arc-erbta cpu)))
             (setf (arc-status cpu) erst
                   (arc-bta cpu) erbta
                   (arc-npc cpu) eret)
             (when (/= (bit-at erst 6) 0) ; DE=1: resume delay slot
               (setf (arc-dly cpu) 1
                     (arc-dtarget cpu) erbta
                     (arc-dtaken cpu) 1
                     (arc-dcall cpu) 0))))
          ;; Returning from active ARCv2 interrupt (AUX_IRQ_ACT[15:0] != 0)
          ((/= (logand act #xFFFF) 0)
           (let ((low (logand act #xFFFF))
                 (lvl 0))
             (declare (type (unsigned-byte 32) low) (type (unsigned-byte 8) lvl))
             (loop while (and (< lvl 16) (= (logand low (ash 1 lvl)) 0))
                   do (setq lvl (+ lvl 1)))
             (let* ((new-act (logandc2 act (ash 1 lvl)))
                    (rest-st (arc-status32-p0 cpu))
                    (ret-pc (aref (arc-gpr cpu) 29))) ; r29 = ILINK
               (when (= (logand new-act #xFFFF) 0)
                 (when (/= (bit-at new-act 31) 0)
                   (setq rest-st (logior rest-st #x80))) ; restore User mode U=1
                 (setq new-act (logand new-act #x7FFFFFFF)))
               (setf (arc-aux-irq-act cpu) new-act
                     (arc-status cpu) rest-st
                     (arc-npc cpu) ret-pc))))
          ;; Fallback / direct ERSTATUS+ERET restore
          (t
           (setf (arc-status cpu) (arc-erstatus cpu)
                 (arc-npc cpu) (arc-eret cpu))))))
  0)

(defun arc-do-sleep (cpu has-op val)
  "Execute SLEEP [u6/r]: check U/US privilege, optionally update IE/E, then sleep or raise :sleep."
  (declare (type arc cpu) (type (unsigned-byte 8) has-op) (type (unsigned-byte 32) val))
  (let ((st (arc-status cpu)))
    (declare (type (unsigned-byte 32) st))
    (if (and (= (bit-at st 7) 1) (= (bit-at st 20) 0))
        (with-isa (arc32) (raise :privileged))
        (progn
          (when (and (/= has-op 0) (= (bit-at st 7) 0) (/= (logand val #x10) 0))
            (setf (arc-status cpu)
                  (logior (logand st #x7FFFFFE1) #x80000000 (ash (logand val #x0F) 1))))
          (if (/= (arc-sys-mode cpu) 0)
              (setf (arc-sleeping cpu) 1)
              (with-isa (arc32) (raise :sleep))))))
  0)

(defun arc-do-trap (cpu param)
  "Execute TRAP_S u6 / TRAP0: record parameter for ECR[7:0] and raise :trap."
  (declare (type arc cpu) (type (unsigned-byte 32) param))
  (setf (arc-trap-param cpu) (logand param #xFF))
  (with-isa (arc32) (raise :trap))
  0)

(defun arc-do-swi (cpu param)
  "Execute SWI / SWI_S [u6]: record parameter for ECR[7:0] and raise :swi."
  (declare (type arc cpu) (type (unsigned-byte 32) param))
  (setf (arc-trap-param cpu) (logand param #xFF))
  (with-isa (arc32) (raise :swi))
  0)
