;;;; sys.lisp - OpenRISC 1000 Special-Purpose Registers (SPRs), PIC interrupt controller, and Tick Timer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [OR1KARCH] chapters 4 (SPRs), 12 (PIC), 13 (Tick Timer),
;;;; [QEMU] target/openrisc/sys_helper.c (facts only).

(in-package :isa.or1k)

;;; ---- SPR address constants (Group[15:11] << 11 | Reg[10:0]) ----------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +spr-vr+       #x0000) ; Version Register (Group 0)
  (defconstant +spr-upr+      #x0001) ; Unit Present Register
  (defconstant +spr-cpucfgr+  #x0002) ; CPU Configuration Register
  (defconstant +spr-dmmucfgr+ #x0003) ; Data MMU Configuration Register
  (defconstant +spr-immucfgr+ #x0004) ; Instruction MMU Configuration Register
  (defconstant +spr-vr2+      #x0009) ; Version Register 2
  (defconstant +spr-avr+      #x000A) ; Architecture Version Register
  (defconstant +spr-evbar+    #x000B) ; Exception Vector Base Address Register
  (defconstant +spr-aecr+     #x000C) ; Arithmetic Exception Control Register
  (defconstant +spr-aesr+     #x000D) ; Arithmetic Exception Status Register
  (defconstant +spr-npc+      #x0010) ; Next PC
  (defconstant +spr-sr+       #x0011) ; Supervision Register
  (defconstant +spr-ppc+      #x0012) ; Previous PC
  (defconstant +spr-fpcsr+    #x0014) ; Floating-Point Control Status Register
  (defconstant +spr-epcr+     #x0020) ; Exception PC Register 0
  (defconstant +spr-eear+     #x0030) ; Exception Effective Address Register 0
  (defconstant +spr-esr+      #x0040) ; Exception SR 0

  (defconstant +spr-dmmucr+   #x0800) ; Data MMU Control Register (Group 1)
  (defconstant +spr-dmmupr+   #x0801) ; Data MMU Protection Register
  (defconstant +spr-dtlbeir+  #x0802) ; DTLB Entry Invalidate Register

  (defconstant +spr-immucr+   #x1000) ; Instruction MMU Control Register (Group 2)
  (defconstant +spr-immupr+   #x1001) ; Instruction MMU Protection Register
  (defconstant +spr-itlbeir+  #x1002) ; ITLB Entry Invalidate Register

  (defconstant +spr-maclo+    #x2801) ; MAC Low (Group 5)
  (defconstant +spr-machi+    #x2802) ; MAC High

  (defconstant +spr-picmr+    #x4800) ; PIC Mask Register (Group 9)
  (defconstant +spr-picsr+    #x4802) ; PIC Status Register

  (defconstant +spr-ttmr+     #x5000) ; Tick Timer Mode Register (Group 10)
  (defconstant +spr-ttcr+     #x5001)) ; Tick Timer Count Register

(defun or1k-supervisor-p (cpu)
  "Non-zero when CPU is in Supervisor Mode (SR.SM = 1)."
  (declare (type or1k cpu))
  (logand (or1k-sr cpu) +sr-sm+))

;;; ---- Macro-driven SPR Read / Write Dispatch --------------------------------

(defmacro defor1k-spr-table (&rest entries)
  "Generate OR1K-SPR-READ and OR1K-SPR-WRITE with range dispatch for GPRs and DTLB/ITLB arrays."
  (let ((resolved (mapcar (lambda (e)
                            (list (if (symbolp (first e)) (symbol-value (first e)) (first e))
                                  (second e) (third e)))
                          entries)))
    `(progn
       (defun or1k-spr-read (cpu idx)
         "Read 16-bit SPR address IDX (group in bits 15:11, reg in bits 10:0)."
         (declare (type or1k cpu) (type u16 idx))
         (cond
           ((and (>= idx #x0400) (<= idx #x041F)) (aref (or1k-r cpu) (- idx #x0400)))
           ((and (>= idx #x0A00) (<= idx #x0A3F)) (aref (or1k-dtlbmr cpu) (- idx #x0A00)))
           ((and (>= idx #x0B00) (<= idx #x0B3F)) (aref (or1k-dtlbtr cpu) (- idx #x0B00)))
           ((and (>= idx #x1200) (<= idx #x123F)) (aref (or1k-itlbmr cpu) (- idx #x1200)))
           ((and (>= idx #x1300) (<= idx #x133F)) (aref (or1k-itlbtr cpu) (- idx #x1300)))
           (t (case idx
                ,@(mapcar (lambda (e) `(,(first e) ,(second e))) resolved)
                (t (aref (or1k-spr cpu) (logand idx #x0FFF)))))))

       (defun or1k-spr-write (cpu idx val)
         "Write 32-bit VAL to 16-bit SPR address IDX."
         (declare (type or1k cpu) (type u16 idx) (type u32 val))
         (let ((v (wrap 32 val)))
           (cond
             ((and (>= idx #x0400) (<= idx #x041F))
              (let ((r (- idx #x0400)))
                (when (/= r 0) (setf (aref (or1k-r cpu) r) v))))
             ((and (>= idx #x0A00) (<= idx #x0A3F))
              (setf (aref (or1k-dtlbmr cpu) (- idx #x0A00)) v))
             ((and (>= idx #x0B00) (<= idx #x0B3F))
              (setf (aref (or1k-dtlbtr cpu) (- idx #x0B00)) v))
             ((and (>= idx #x1200) (<= idx #x123F))
              (setf (aref (or1k-itlbmr cpu) (- idx #x1200)) v))
             ((and (>= idx #x1300) (<= idx #x133F))
              (setf (aref (or1k-itlbtr cpu) (- idx #x1300)) v))
             (t (case idx
                  ,@(remove nil (mapcar (lambda (e) (when (third e) `(,(first e) ,(third e)))) resolved))
                  (t (setf (aref (or1k-spr cpu) (logand idx #x0FFF)) v))))))
         nil))))

(defor1k-spr-table
  ;; Read-only architectural identification & configuration SPRs (Group 0)
  (+spr-vr+       (or1k-vr cpu)       nil)
  (+spr-upr+      (or1k-upr cpu)      nil)
  (+spr-cpucfgr+  (with-isa (or1k)
                    (feature-case (:delay-slot (or1k-cpucfgr cpu))
                                  (t (logior (or1k-cpucfgr cpu) #x00000400))))
                  nil)
  (+spr-dmmucfgr+ (or1k-dmmucfgr cpu) nil)
  (+spr-immucfgr+ (or1k-immucfgr cpu) nil)
  (+spr-vr2+      (or1k-vr2 cpu)      nil)
  (+spr-avr+      (or1k-avr cpu)      nil)
  ;; Read/write System SPRs (Group 0)
  (+spr-evbar+    (or1k-evbar cpu)    (setf (or1k-evbar cpu) (logand v #xFFFFE000)))
  (+spr-aecr+     (or1k-aecr cpu)     (setf (or1k-aecr cpu) v))
  (+spr-aesr+     (or1k-aesr cpu)     (setf (or1k-aesr cpu) v))
  (+spr-npc+      (or1k-npc cpu)      (setf (or1k-npc cpu) v))
  (+spr-sr+       (logior (or1k-sr cpu) +sr-fo+)
                  (setf (or1k-sr cpu) (logior v +sr-fo+)))
  (+spr-ppc+      (or1k-ppc cpu)      (setf (or1k-ppc cpu) v))
  (+spr-fpcsr+    (or1k-fpcsr cpu)    (setf (or1k-fpcsr cpu) v))
  (+spr-epcr+     (or1k-epcr cpu)     (setf (or1k-epcr cpu) v))
  (+spr-eear+     (or1k-eear cpu)     (setf (or1k-eear cpu) v))
  (+spr-esr+      (or1k-esr cpu)      (setf (or1k-esr cpu) (logior v +sr-fo+)))
  ;; DMMU & IMMU Control / Invalidate SPRs (Groups 1 & 2)
  (+spr-dmmucr+   (or1k-dmmucr cpu)   (setf (or1k-dmmucr cpu) v))
  (+spr-dmmupr+   (or1k-dmmupr cpu)   (setf (or1k-dmmupr cpu) v))
  (+spr-dtlbeir+  0                   (or1k-dtlb-inv cpu v))
  (+spr-immucr+   (or1k-immucr cpu)   (setf (or1k-immucr cpu) v))
  (+spr-immupr+   (or1k-immupr cpu)   (setf (or1k-immupr cpu) v))
  (+spr-itlbeir+  0                   (or1k-itlb-inv cpu v))
  ;; MAC SPRs (Group 5)
  (+spr-maclo+    (or1k-maclo cpu)    (setf (or1k-maclo cpu) v))
  (+spr-machi+    (or1k-machi cpu)    (setf (or1k-machi cpu) v))
  ;; PIC SPRs (Group 9): writing 1-bits to PICSR clears pending edge interrupts
  (+spr-picmr+    (or1k-picmr cpu)    (setf (or1k-picmr cpu) v))
  (+spr-picsr+    (or1k-picsr cpu)    (setf (or1k-picsr cpu) (logandc2 (or1k-picsr cpu) v)))
  ;; Tick Timer SPRs (Group 10): writing TTMR clears IP when bit 28 is 0
  (+spr-ttmr+     (or1k-ttmr cpu)     (setf (or1k-ttmr cpu) v))
  (+spr-ttcr+     (or1k-ttcr cpu)     (setf (or1k-ttcr cpu) v)))

;;; ---- PIC & Tick Timer helpers ([OR1KARCH] ch. 12-13) -----------------------

(defun or1k-pic-raise-irq (cpu irq)
  "Assert external PIC interrupt line IRQ (0..31) in PICSR."
  (declare (type or1k cpu) (type u8 irq))
  (setf (or1k-picsr cpu) (logior (or1k-picsr cpu) (wrap 32 (ash 1 (logand irq 31)))))
  nil)

(defun or1k-pic-lower-irq (cpu irq)
  "Deassert external PIC interrupt line IRQ (0..31) in PICSR."
  (declare (type or1k cpu) (type u8 irq))
  (setf (or1k-picsr cpu) (logandc2 (or1k-picsr cpu) (wrap 32 (ash 1 (logand irq 31)))))
  nil)

(defun or1k-tick-timer (cpu ticks)
  "Advance OpenRISC Tick Timer by TICKS cycles; handles modes 1=restart, 2=single-run, 3=continuous."
  (declare (type or1k cpu) (type u32 ticks))
  (let* ((ttmr (or1k-ttmr cpu))
         (mode (bit-field ttmr 30 2)))
    (when (/= mode 0)
      (let* ((tp (logand ttmr #x0FFFFFFF))
             (cnt (wrap 32 (+ (or1k-ttcr cpu) ticks))))
        (setf (or1k-ttcr cpu) cnt)
        (when (= (logand cnt #x0FFFFFFF) tp)
          ;; Period match: latch IP (bit 28) if IE (bit 29) is set
          (when (/= (bit-at ttmr 29) 0)
            (setq ttmr (logior ttmr #x10000000)))
          (cond
            ((= mode 1) (setf (or1k-ttcr cpu) 0))                     ; restart mode
            ((= mode 2) (setq ttmr (logandc2 ttmr #xC0000000))))      ; single-run stops
          (setf (or1k-ttmr cpu) ttmr)))))
  nil)
