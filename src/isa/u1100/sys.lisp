;;;; sys.lisp - UNIVAC 1108 / Unisys 2200 system mode: PSR/Designators, guard privilege, ASA/ICS, I/O channels.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [U1108-R1] ch. 9 (Processor State Register, Guard Mode, Interrupts, I/O
;;;; channels 075, Privileged Instructions 072/073) and Unisys 2200 Extended
;;;; Mode Designator Register & Interrupt Control Stack (ICS) *(unverified)*.

(in-package :isa.u1100)

;;; ---- PSR & Designator Register Synchronization -----------------------------

(defun u1100-guard-p (cpu)
  "Non-zero when CPU is in non-privileged Guard / User Mode."
  (declare (type u1100 cpu))
  (if (= (u1100-sys-mode cpu) 0)
      0
      (if (/= (u1100-basic-mode-p cpu) 0)
          (if (/= (logand (u1100-psr cpu) +d-guard+) 0) 1 0)
          (if (/= (bit-field (u1100-desig cpu) 20 2) 0) 1 0))))

(defun u1100-pack-psr (cpu)
  "Pack 36-bit architectural 1108 PSR word: D8..D0 in bits 35..27, QW in bit 26, P in bits 17..0 ([U1108-R1] Fig. 9-1)."
  (declare (type u1100 cpu))
  (let ((p (u1100-psr cpu))
        (pc (bit-field (u1100-pc cpu) 0 18))
        (w 0))
    (declare (type (unsigned-byte 32) p pc) (type (unsigned-byte 64) w))
    ;; Map D0..D8 from u1100-psr bits 0..8 into PSR word bits 27..35
    (setq w (logior (ash (the (unsigned-byte 64) (logand p #x1FF)) 27)
                    (if (/= (logand p +psr-qw+) 0) (ash (the (unsigned-byte 64) 1) 26) 0)
                    pc))
    (wrap 36 w)))

(defun u1100-unpack-psr (cpu word)
  "Load 36-bit architectural 1108 PSR word into u1100-psr, u1100-desig, and u1100-npc."
  (declare (type u1100 cpu) (type (unsigned-byte 64) word))
  (let* ((w (wrap 36 word))
         (d-bits (bit-field w 27 9))
         (qw-bit (if (/= (bit-at w 26) 0) +psr-qw+ 0))
         (new-p (bit-field w 0 18)))
    (declare (type (unsigned-byte 64) w) (type (unsigned-byte 32) d-bits qw-bit new-p))
    (setf (u1100-psr cpu) (logior d-bits qw-bit)
          (u1100-npc cpu) new-p)
    ;; Keep 2200 Designator Register synchronized with Basic Mode PSR bits
    (let ((d (u1100-desig cpu)))
      (declare (type (unsigned-byte 64) d))
      (setq d (logand d (logxor +m36+ (logior +db-defer+ +db-pp-mask+ +db-exec-regs+ +db-carry+ +db-overflow+ +db-qw+))))
      (when (= (logand d-bits +d-defer+) 0)    (setq d (logior d +db-defer+)))
      (when (/= (logand d-bits +d-guard+) 0)   (setq d (logior d (ash 3 20))))
      (when (/= (logand d-bits +d-exec+) 0)    (setq d (logior d +db-exec-regs+)))
      (when (/= (logand d-bits +d-carry+) 0)   (setq d (logior d +db-carry+)))
      (when (/= (logand d-bits +d-overflow+) 0) (setq d (logior d +db-overflow+)))
      (when (/= qw-bit 0)                      (setq d (logior d +db-qw+)))
      (setf (u1100-desig cpu) d)))
  nil)

(defun u1100-set-desig (cpu val)
  "Write 36-bit Unisys 2200 Designator Register and mirror flags into u1100-psr."
  (declare (type u1100 cpu) (type (unsigned-byte 64) val))
  (let* ((d (wrap 36 val))
         (pp (bit-field d 20 2))
         (p (logand (u1100-psr cpu) (logior +d-divfault+ +d-rel+ +d-abs+ +d-ext-int+))))
    (declare (type (unsigned-byte 64) d) (type (unsigned-byte 8) pp) (type (unsigned-byte 32) p))
    (when (/= (logand d +db-carry+) 0)     (setq p (logior p +d-carry+)))
    (when (/= (logand d +db-overflow+) 0)  (setq p (logior p +d-overflow+)))
    (when (/= pp 0)                        (setq p (logior p +d-guard+)))
    (when (= (logand d +db-defer+) 0)      (setq p (logior p +d-defer+)))
    (when (/= (logand d +db-exec-regs+) 0) (setq p (logior p +d-exec+)))
    (when (/= (logand d +db-qw+) 0)        (setq p (logior p +psr-qw+)))
    (setf (u1100-desig cpu) d
          (u1100-psr cpu) p))
  nil)

;;; ---- Privileged Instructions in System Mode ([U1108-R1] ch. 6 & 9) ---------

(defmacro with-u1100-priv (cpu insn &body body)
  `(if (/= (u1100-guard-p ,cpu) 0)
       (with-u1100 (raise :guard :address ,insn))
       (progn ,@body)))

(defun u1100-sys-lps (cpu u abits insn)
  "LPS (072-15): Load Processor State Register from (U) (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn) (type (unsigned-byte 8) abits))
  (with-u1100-priv cpu insn
    (let ((w (u11-read cpu u abits)))
      (declare (type (unsigned-byte 64) w))
      (when (= (u1100-exc cpu) 0)
        (u1100-unpack-psr cpu w))))
  nil)

(defun u1100-sys-lsl (cpu u abits insn)
  "LSL (072-16): Load Storage Limits Register from (U) (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn) (type (unsigned-byte 8) abits))
  (with-u1100-priv cpu insn
    (let ((w (u11-read cpu u abits)))
      (declare (type (unsigned-byte 64) w))
      (when (= (u1100-exc cpu) 0)
        (u1100-load-slr cpu w))))
  nil)

(defun u1100-sys-paij (cpu u insn)
  "PAIJ (072-13): Prevent All Interrupts and Jump to U (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn))
  (with-u1100-priv cpu insn
    (setf (u1100-psr cpu) (logior (u1100-psr cpu) +d-defer+ +d-ext-int+)
          (u1100-desig cpu) (logand (u1100-desig cpu) (logxor +m36+ +db-defer+))
          (u1100-npc cpu) (bit-field u 0 18)))
  nil)

(defun u1100-sys-aaij (cpu u insn)
  "AAIJ (074-07): Allow All Interrupts and Jump to U (privileged in Guard Mode)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn))
  (with-u1100-priv cpu insn
    (setf (u1100-psr cpu) (logand (u1100-psr cpu) (lognot (logior +d-defer+ +d-ext-int+)))
          (u1100-desig cpu) (logior (u1100-desig cpu) +db-defer+)
          (u1100-npc cpu) (bit-field u 0 18)))
  nil)

(defun u1100-sys-scn (cpu u abits insn)
  "SCN (072-14): System Control word write from (U) (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn) (type (unsigned-byte 8) abits))
  (with-u1100-priv cpu insn
    (let ((w (u11-read cpu u abits)))
      (when (= (u1100-exc cpu) 0)
        (setf (u1100-sys-ctrl cpu) w))))
  nil)

(defun u1100-sys-iii (cpu u insn)
  "III (073-14): Initiate Interprocessor Interrupt (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn))
  (with-u1100-priv cpu insn
    (setf (u1100-ipi-out cpu) (bit-field u 0 18)
          (u1100-irq-pend cpu) (logior (u1100-irq-pend cpu) 2)))
  nil)

(defun u1100-sys-sil (cpu u abits insn)
  "SIL (073-15): Store Interrupt Lockout / SLR word to (U) (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn) (type (unsigned-byte 8) abits))
  (with-u1100-priv cpu insn
    (u11-write cpu u abits (u1100-slr cpu)))
  nil)

(defun u1100-sys-lcr (cpu u abits insn)
  "LCR (073-16): Load Real-Time / Quantum Clock Register from (U) and enable clock (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u insn) (type (unsigned-byte 8) abits))
  (with-u1100-priv cpu insn
    (let ((w (u11-read cpu u abits)))
      (declare (type (unsigned-byte 64) w))
      (when (= (u1100-exc cpu) 0)
        (setf (u1100-rtc cpu) w
              (u1100-rtc-en cpu) (if (/= w 0) 1 0)))))
  nil)

(defun u1100-sys-ts (cpu u abits)
  "TS (073-17): Test and Set bit 30 (S1 MSB) of (U); raises :ts if already set, else sets bit 30 ([U1108-R1] 6-61)."
  (declare (type u1100 cpu) (type (unsigned-byte 64) u) (type (unsigned-byte 8) abits))
  (let ((w (u11-read cpu u abits)))
    (declare (type (unsigned-byte 64) w))
    (when (= (u1100-exc cpu) 0)
      (if (/= (bit-at w 30) 0)
          (with-u1100 (raise :ts :address u))
          (u11-write cpu u abits (logior w (ash (the (unsigned-byte 64) 1) 30))))))
  nil)

;;; ---- I/O Channel Instructions (075-00..17, privileged) -----------------------
;;; Channel number is a (0..15). Minor code j selects channel operation ([U1108-R1] ch. 9 *(unverified)*):
;;;   00=LIC (load input access), 01=LOC (load output access), 02=LFC (load function),
;;;   03=LICM/monitor, 04=SIC (store input status), 05=SOC (store output status),
;;;   06=DIC (disconnect input), 07=DOC (disconnect output),
;;;   10=TIC (test input active/skip), 11=TOC (test output active/skip),
;;;   12=TFC (test function/skip), 13..17=channel control/clear.

(defun u1100-sys-io (cpu j a u abits insn)
  "Execute 1108 I/O channel instruction 075-J on channel A (0..15) with address U (privileged)."
  (declare (type u1100 cpu) (type (unsigned-byte 8) j a abits) (type (unsigned-byte 64) u insn))
  (with-u1100-priv cpu insn
    (let ((ch (logand a 15))
          (bit (ash (the (unsigned-byte 32) 1) (logand a 15))))
      (declare (type (unsigned-byte 8) ch) (type (unsigned-byte 32) bit))
      (case j
        ;; Load Input Channel (LIC): U word holds count(35..18) | addr(17..0)
        (#o00
         (let ((w (u11-read cpu u abits)))
           (when (= (u1100-exc cpu) 0)
             (setf (aref (u1100-ch-addr cpu) ch) (bit-field w 0 18)
                   (aref (u1100-ch-cnt cpu) ch) (bit-field w 18 18)
                   (u1100-ch-dir cpu) (logand (u1100-ch-dir cpu) (lognot bit))
                   (u1100-ch-active cpu) (logior (u1100-ch-active cpu) bit)))))
        ;; Load Output Channel (LOC)
        (#o01
         (let ((w (u11-read cpu u abits)))
           (when (= (u1100-exc cpu) 0)
             (setf (aref (u1100-ch-addr cpu) ch) (bit-field w 0 18)
                   (aref (u1100-ch-cnt cpu) ch) (bit-field w 18 18)
                   (u1100-ch-dir cpu) (logior (u1100-ch-dir cpu) bit)
                   (u1100-ch-active cpu) (logior (u1100-ch-active cpu) bit)))))
        ;; Load Function Channel (LFC)
        (#o02
         (let ((w (u11-read cpu u abits)))
           (when (= (u1100-exc cpu) 0)
             (setf (aref (u1100-ch-func cpu) ch) w
                   (u1100-ch-active cpu) (logior (u1100-ch-active cpu) bit)))))
        ;; Store Channel Control Word (SIC / SOC)
        ((#o04 #o05)
         (let ((cw (logior (ash (the (unsigned-byte 64) (aref (u1100-ch-cnt cpu) ch)) 18)
                           (aref (u1100-ch-addr cpu) ch))))
           (u11-write cpu u abits cw)))
        ;; Disconnect Channel (DIC / DOC / DFC)
        ((#o06 #o07 #o13)
         (setf (u1100-ch-active cpu) (logand (u1100-ch-active cpu) (lognot bit))
               (u1100-irq-pend cpu) (logand (u1100-irq-pend cpu) (lognot (ash bit 16)))))
        ;; Test Channel Active and Skip (TIC / TOC / TFC)
        ((#o10 #o11 #o12)
         (when (/= (logand (u1100-ch-active cpu) bit) 0)
           (setf (u1100-npc cpu) (wrap abits (+ (u1100-pc cpu) 2)))))
        ;; Clear Channel Interrupt / Control
        (t
         (setf (u1100-irq-pend cpu) (logand (u1100-irq-pend cpu) (lognot (ash bit 16))))))))
  nil)

(defun u1100-io-complete (cpu ch)
  "Mark I/O channel CH (0..15) transfer complete and assert its channel interrupt."
  (declare (type u1100 cpu) (type (unsigned-byte 8) ch))
  (let ((bit (ash (the (unsigned-byte 32) 1) (logand ch 15))))
    (declare (type (unsigned-byte 32) bit))
    (setf (u1100-ch-active cpu) (logand (u1100-ch-active cpu) (lognot bit))
          (u1100-irq-pend cpu) (logior (u1100-irq-pend cpu) (ash bit 16))))
  nil)

;;; ---- Interrupt & Exception Delivery (ASA & ICS) ----------------------------

(defmacro defu1100-vectors (&rest pairs)
  `(defun u1100-exc-vector (exc)
     "Return MSR word offset for UNIVAC 1108 / 2200 exception EXC ([U1108-R1] Table 9-1)."
     (declare (type (unsigned-byte 8) exc))
     (case exc
       ,@(mapcar (lambda (p)
                   `(,(if (symbolp (first p)) (symbol-value (first p)) (first p)) ,(second p)))
                 pairs)
       (t #o241))))

(defu1100-vectors
  (+exc-limit+   #o240)  ; Storage Limits / Bank Bounds Violation
  (+exc-illegal+ #o241)  ; Illegal Operation
  (+exc-guard+   #o241)  ; Guard Mode / Privilege Violation
  (+exc-er+      #o242)  ; Executive Request (ER)
  (+exc-ts+      #o244)  ; Test and Set (TS)
  (+exc-divide+  #o247)  ; Divide Fault
  (+exc-irq+     #o250)  ; External / Clock / IPI / I/O Interrupt
  (+exc-bdt+     #o251)) ; Extended Mode BDT / Void Base Exception

(defun u1100-deliver-exc (cpu)
  "Deliver pending exception or interrupt in system mode via 1108 ASA or 2200 ICS.
Returns 1 if delivered, 0 if none (or halt/refused)."
  (declare (type u1100 cpu))
  (let ((exc (u1100-exc cpu)))
    (declare (type (unsigned-byte 8) exc))
    (when (or (= exc +exc-none+) (= exc +exc-halt+) (= exc +exc-refused+) (= exc +exc-float+))
      (return-from u1100-deliver-exc 0))
    (let* ((vec (wrap 32 (+ (u1100-msr cpu) (u1100-exc-vector exc))))
           (saved-psr (u1100-pack-psr cpu))
           ;; For ER and IRQ, return P is npc (next insn); for faults, faulting P
           (ret-p (if (or (= exc +exc-er+) (= exc +exc-irq+)) (u1100-npc cpu) (u1100-pc cpu)))
           (psr-with-ret (dpb ret-p (byte 18 0) saved-psr)))
      (declare (type (unsigned-byte 32) vec ret-p) (type (unsigned-byte 64) saved-psr psr-with-ret))
      (if (/= (u1100-basic-mode-p cpu) 0)
          ;; Basic Mode (1108): save into Activity Save Area (ASA)
          (let ((asa (u1100-asa-base cpu)))
            (declare (type (unsigned-byte 32) asa))
            (u1100-set-word cpu asa psr-with-ret)
            (u1100-set-word cpu (+ asa 1) (u1100-bad cpu))
            (u1100-set-word cpu (+ asa 2) (u1100-slr cpu))
            (u1100-set-word cpu (+ asa 3) (the (unsigned-byte 64) exc)))
          ;; Extended Mode (2200): push 8-word Interrupt Control Stack (ICS) frame
          (let* ((ptr (u1100-ics-ptr cpu))
                 (frame (wrap 32 (+ (u1100-ics-base cpu) ptr))))
            (declare (type (unsigned-byte 32) ptr frame))
            (u1100-set-word cpu frame (the (unsigned-byte 64) ret-p))          ; PAR (PC)
            (u1100-set-word cpu (+ frame 1) (u1100-desig cpu))                ; Designator Register
            (u1100-set-word cpu (+ frame 2) (the (unsigned-byte 64) exc))     ; ISW0 (class/code)
            (u1100-set-word cpu (+ frame 3) (u1100-bad cpu))                  ; ISW1 (faulting addr/insn)
            (u1100-set-word cpu (+ frame 4) psr-with-ret)                     ; Saved 1108 PSR
            (u1100-set-word cpu (+ frame 5) (u1100-slr cpu))                  ; Saved SLR
            (u1100-set-word cpu (+ frame 6) (the (unsigned-byte 64) (u1100-irq-pend cpu)))
            (u1100-set-word cpu (+ frame 7) 0)
            (when (< (+ ptr 8) (u1100-ics-limit cpu))
              (setf (u1100-ics-ptr cpu) (+ ptr 8)))))
      ;; Enter Executive Basic Mode: clear Guard(D3), set Defer(D4), Exec Regs(D6), Absolute(D7), Basic(DB16); PP=0
      ;; Setting +db-basic+ ensures handler fetch at VEC uses absolute addressing instead of user B0.
      (setf (u1100-psr cpu)
            (logior (logand (u1100-psr cpu) (lognot +d-guard+))
                    +d-defer+ +d-exec+ +d-abs+))
      (setf (u1100-desig cpu)
            (logior (logand (u1100-desig cpu) (logxor +m36+ (logior +db-defer+ +db-pp-mask+)))
                    +db-exec-regs+ +db-basic+))
      ;; Jump to interrupt vector (MSR + offset)
      (setf (u1100-pc cpu) vec
            (u1100-npc cpu) vec
            (u1100-exc cpu) +exc-none+)
      1)))

(defun u1100-user-return (cpu)
  "Restore activity state from ASA (Basic Mode) or pop ICS frame (Extended Mode) (2200 UR equivalent)."
  (declare (type u1100 cpu))
  (if (/= (u1100-basic-mode-p cpu) 0)
      (let* ((asa (u1100-asa-base cpu))
             (saved-psr (u1100-word cpu asa))
             (saved-slr (u1100-word cpu (+ asa 2))))
        (declare (type (unsigned-byte 32) asa) (type (unsigned-byte 64) saved-psr saved-slr))
        (u1100-load-slr cpu saved-slr)
        (u1100-unpack-psr cpu saved-psr)
        (setf (u1100-pc cpu) (u1100-npc cpu)))
      (let ((ptr (u1100-ics-ptr cpu)))
        (declare (type (unsigned-byte 32) ptr))
        (when (>= ptr 8)
          (let* ((nptr (- ptr 8))
                 (frame (wrap 32 (+ (u1100-ics-base cpu) nptr)))
                 (ret-p (bit-field (u1100-word cpu frame) 0 18))
                 (desig (u1100-word cpu (+ frame 1)))
                 (saved-slr (u1100-word cpu (+ frame 5))))
            (declare (type (unsigned-byte 32) nptr frame ret-p) (type (unsigned-byte 64) desig saved-slr))
            (setf (u1100-ics-ptr cpu) nptr)
            (u1100-load-slr cpu saved-slr)
            (u1100-set-desig cpu desig)
            (setf (u1100-pc cpu) ret-p
                  (u1100-npc cpu) ret-p)))))
  nil)

(defun u1100-raise-irq (cpu mask)
  "Assert pending interrupt bits MASK (bit0=clock, bit1=IPI, bits16..31=I/O channels 0..15)."
  (declare (type u1100 cpu) (type (unsigned-byte 32) mask))
  (setf (u1100-irq-pend cpu) (logior (u1100-irq-pend cpu) mask))
  nil)

(defun u1100-tick-clock (cpu)
  "Decrement 36-bit Real-Time / Quantum Clock when enabled; assert clock IRQ (bit 0) on reaching 0."
  (declare (type u1100 cpu))
  (when (/= (u1100-rtc-en cpu) 0)
    (let ((c (u1100-rtc cpu)))
      (declare (type (unsigned-byte 64) c))
      (if (<= c 1)
          (setf (u1100-rtc cpu) 0
                (u1100-rtc-en cpu) 0
                (u1100-irq-pend cpu) (logior (u1100-irq-pend cpu) 1))
          (setf (u1100-rtc cpu) (- c 1)))))
  nil)

(defun u1100-check-irqs (cpu)
  "Deliver highest-priority pending interrupt when not deferred (D4=0 / DB13=1). Returns 1 if taken."
  (declare (type u1100 cpu))
  (let ((pend (u1100-irq-pend cpu)))
    (declare (type (unsigned-byte 32) pend))
    (when (and (/= pend 0)
               (= (logand (u1100-psr cpu) +d-defer+) 0))
      ;; Clear lowest set pending bit and deliver via +exc-irq+
      (let ((low (logand pend (wrap 32 (- 0 pend)))))
        (declare (type (unsigned-byte 32) low))
        (setf (u1100-irq-pend cpu) (logand pend (lognot low))
              (u1100-bad cpu) (the (unsigned-byte 64) low)
              (u1100-npc cpu) (u1100-pc cpu)
              (u1100-exc cpu) +exc-irq+))
      (return-from u1100-check-irqs (u1100-deliver-exc cpu))))
  0)

(defun u1100-reset-sys (cpu pc &optional (basic-p 1) (msr 0))
  "Reset UNIVAC 1100 / 2200 into Executive system mode at PC (BASIC-P 1=Basic Mode, 0=Extended Mode)."
  (declare (type u1100 cpu) (type (unsigned-byte 32) pc msr) (type (unsigned-byte 8) basic-p))
  (setf (u1100-sys-mode cpu) 1
        (u1100-pc cpu) pc
        (u1100-npc cpu) pc
        (u1100-psr cpu) (logior +d-defer+ +d-exec+ +d-abs+)
        (u1100-desig cpu) (logior +db-exec-regs+ (if (/= basic-p 0) +db-basic+ 0))
        (u1100-msr cpu) msr
        (u1100-asa-base cpu) #o400
        (u1100-slr cpu) 0
        (u1100-bi cpu) 0
        (u1100-bd cpu) 0
        (u1100-bs cpu) 0
        (u1100-ilow cpu) 0
        (u1100-ihi cpu) #o777777
        (u1100-dlow cpu) 0
        (u1100-dhi cpu) #o777777
        (u1100-cur-breg cpu) 1
        (u1100-ics-base cpu) #o1000
        (u1100-ics-ptr cpu) 0
        (u1100-ics-limit cpu) #o400
        (u1100-irq-pend cpu) 0
        (u1100-rtc cpu) 0
        (u1100-rtc-en cpu) 0
        (u1100-ch-active cpu) 0
        (u1100-ch-dir cpu) 0
        (u1100-exc cpu) +exc-none+
        (u1100-ex cpu) 0
        (u1100-bad cpu) 0)
  (dotimes (i 32)
    (setf (aref (u1100-b-base cpu) i) 0
          (aref (u1100-b-low cpu) i) 0
          (aref (u1100-b-hi cpu) i) 0
          (aref (u1100-b-attr cpu) i) +battr-void+))
  (dotimes (i 8)
    (setf (aref (u1100-bdt-base cpu) i) 0
          (aref (u1100-bdt-limit cpu) i) 0))
  (dotimes (i 16)
    (setf (aref (u1100-ch-addr cpu) i) 0
          (aref (u1100-ch-cnt cpu) i) 0
          (aref (u1100-ch-func cpu) i) 0))
  nil)
