;;;; nvic.lisp - ARMv7-M / ARMv8-M Nested Vectored Interrupt Controller, SCB, and SysTick.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [ARMV7M] (ARMv7-M Architecture Reference Manual, ARM DDI 0403E.e,
;;;; Sections B3.2 System Control Block, B3.3 SysTick, B3.4 NVIC; offsets
;;;; within the 4 KiB System Control Space at E000E000h..E000EFFCh):
;;;;   004h          ICTR          (RO) Interrupt Controller Type (INTLINESNUM=7 -> 256)
;;;;   010h..01Ch    SYST_CSR, SYST_RVR, SYST_CVR, SYST_CALIB
;;;;   100h..11Ch    NVIC_ISER0-7  Interrupt Set-Enable (240 external IRQs)
;;;;   180h..19Ch    NVIC_ICER0-7  Interrupt Clear-Enable
;;;;   200h..21Ch    NVIC_ISPR0-7  Interrupt Set-Pending
;;;;   280h..29Ch    NVIC_ICPR0-7  Interrupt Clear-Pending
;;;;   300h..31Ch    NVIC_IABR0-7  (RO) Interrupt Active Bit
;;;;   400h..4ECh    NVIC_IPR0-59  Interrupt Priority (8-bit per IRQ)
;;;;   D00h          CPUID         (RO) default 410FC241h (Cortex-M4 r0p1)
;;;;   D04h          ICSR          Interrupt Control and State Register
;;;;   D08h          VTOR          Vector Table Offset Register
;;;;   D0Ch          AIRCR         Application Interrupt and Reset Control (key 05FAh)
;;;;   D10h          SCR           System Control Register
;;;;   D14h          CCR           Configuration and Control Register (reset 200h STKALIGN)
;;;;   D18h..D20h    SHPR1..SHPR3  System Handler Priority Registers (exc 4..15)
;;;;   D24h          SHCSR         System Handler Control and State Register
;;;;   F00h          STIR          (WO) Software Trigger Interrupt Register
;;;;
;;;; Priorities use signed integers internally: Reset=-3, NMI=-2, HardFault=-1,
;;;; configurable handlers 0..255 (lower value = higher priority). Group
;;;; priority masks off the subpriority bits according to AIRCR.PRIGROUP
;;;; ([ARMV7M] Table B1-4). DEV-IRQ is 1 while any unmasked exception can
;;;; preempt Thread/current execution priority (with PRIMASK=0, FAULTMASK=0,
;;;; BASEPRI=0).

(in-package :dev.irq.nvic)

(defconstant +nvic-irqs+ 240)
(defconstant +nvic-excs+ 256)            ; 0..15 system + 16..255 external IRQ 0..239
(defconstant +nvic-words+ 8)             ; 8 * 32 = 256 (bits 0..239 valid for external)
(defconstant +nvic-stack+ 32)

(defconstant +exc-nmi+ 2)
(defconstant +exc-hardfault+ 3)
(defconstant +exc-memmanage+ 4)
(defconstant +exc-busfault+ 5)
(defconstant +exc-usagefault+ 6)
(defconstant +exc-svcall+ 11)
(defconstant +exc-debugmon+ 12)
(defconstant +exc-pendsv+ 14)
(defconstant +exc-systick+ 15)

(defstruct (nvic (:include dev) (:conc-name nvic-))
  ;; Per-exception state arrays indexed by exception number 0..255
  (enable (make-array +nvic-excs+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (256)))
  (pending (make-array +nvic-excs+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (256)))
  (active (make-array +nvic-excs+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (256)))
  (prio (make-array +nvic-excs+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (256)))
  (line (make-array +nvic-irqs+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (240)))
  ;; Active exception nesting stack
  (act-stack (make-array +nvic-stack+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (32)))
  (act-depth 0 :type u32)
  ;; SysTick registers
  (syst-csr 0 :type u32)
  (syst-rvr 0 :type u32)
  (syst-cvr 0 :type u32)
  (syst-calib #xC0000000 :type u32)       ; NOREF=1, SKEW=1
  ;; SCB registers
  (cpuid #x410FC241 :type u32)           ; Cortex-M4 r0p1
  (vtor 0 :type u32)
  (prigroup 0 :type u32)
  (sysresetreq 0 :type u32)
  (scr 0 :type u32)
  (ccr #x200 :type u32)                  ; STKALIGN=1
  (shcsr-en 0 :type u32))                ; bits 18:16 MEM/BUS/USG fault enables

(defun nvic-group-mask (n)
  "Bitmask selecting group priority bits of an 8-bit priority given AIRCR.PRIGROUP ([ARMV7M] Table B1-4)."
  (declare (type nvic n))
  (let ((pg (logand (nvic-prigroup n) 7)))
    (declare (type u32 pg))
    (if (= pg 7) 0 (logand (wrap 32 (ash #xFF (+ pg 1))) #xFF))))

(defun nvic-exc-prio (n exc)
  "Effective priority of EXC: -2 NMI, -1 HardFault, 0..255 configurable."
  (declare (type nvic n) (type u32 exc))
  (cond ((= exc +exc-nmi+) -2)
        ((= exc +exc-hardfault+) -1)
        (t (aref (nvic-prio n) exc))))

(defun nvic-exc-group-prio (n exc)
  "Group priority of EXC for preemption comparisons."
  (declare (type nvic n) (type u32 exc))
  (let ((p (nvic-exc-prio n exc)))
    (declare (type s32 p))
    (if (< p 0) p (logand p (nvic-group-mask n)))))

(defun nvic-exc-enabled-p (n exc)
  (declare (type nvic n) (type u32 exc))
  (cond ((or (= exc +exc-nmi+) (= exc +exc-hardfault+) (= exc +exc-svcall+)
             (= exc +exc-debugmon+) (= exc +exc-pendsv+) (= exc +exc-systick+))
         t)
        ((= exc +exc-memmanage+) (logbitp 16 (nvic-shcsr-en n)))
        ((= exc +exc-busfault+) (logbitp 17 (nvic-shcsr-en n)))
        ((= exc +exc-usagefault+) (logbitp 18 (nvic-shcsr-en n)))
        ((and (>= exc 16) (< exc +nvic-excs+)) (= (aref (nvic-enable n) exc) 1))
        (t nil)))

(defun nvic-exec-prio (n primask faultmask basepri)
  "Current execution priority considering active exceptions and PRIMASK/FAULTMASK/BASEPRI."
  (declare (type nvic n) (type u32 primask faultmask basepri))
  (let ((ep 256))
    (declare (type s32 ep))
    (when (> (nvic-act-depth n) 0)
      (let* ((top (aref (nvic-act-stack n) (- (nvic-act-depth n) 1)))
             (gp (nvic-exc-group-prio n top)))
        (declare (type u32 top) (type s32 gp))
        (when (< gp ep) (setq ep gp))))
    (when (/= faultmask 0)
      (when (< -1 ep) (setq ep -1)))
    (when (/= primask 0)
      (when (< 0 ep) (setq ep 0)))
    (when (/= (logand basepri #xFF) 0)
      (let ((bp (logand basepri (nvic-group-mask n))))
        (declare (type s32 bp))
        (when (< bp ep) (setq ep bp))))
    ep))

(defun nvic-highest-pending (n)
  "Highest-priority enabled, pending, inactive exception number (0 if none)."
  (declare (type nvic n))
  (let ((best-exc 0)
        (best-prio 256))
    (declare (type u32 best-exc) (type s32 best-prio))
    (dotimes (exc +nvic-excs+)
      (when (and (>= exc 2)
                 (= (aref (nvic-pending n) exc) 1)
                 (= (aref (nvic-active n) exc) 0)
                 (nvic-exc-enabled-p n exc))
        (let ((p (nvic-exc-prio n exc)))
          (declare (type s32 p))
          (when (< p best-prio)
            (setq best-exc exc best-prio p)))))
    best-exc))

(defun nvic-pending-exc (n primask faultmask basepri)
  "Highest-priority pending exception that preempts current execution priority, or 0."
  (declare (type nvic n) (type u32 primask faultmask basepri))
  (let ((cand (nvic-highest-pending n)))
    (declare (type u32 cand))
    (if (= cand 0)
        0
        (let ((ep (nvic-exec-prio n primask faultmask basepri))
              (gp (nvic-exc-group-prio n cand)))
          (declare (type s32 ep gp))
          (if (< gp ep) cand 0)))))

(defun nvic-update (n)
  (declare (type nvic n))
  (setf (dev-irq n) (if (/= (nvic-pending-exc n 0 0 0) 0) 1 0))
  nil)

(defun nvic-ack-exc (n exc)
  "Enter exception EXC: clear pending, mark active, push onto active stack."
  (declare (type nvic n) (type u32 exc))
  (when (and (>= exc 2) (< exc +nvic-excs+))
    (setf (aref (nvic-pending n) exc) 0
          (aref (nvic-active n) exc) 1)
    (let ((d (nvic-act-depth n)))
      (declare (type u32 d))
      (when (< d +nvic-stack+)
        (setf (aref (nvic-act-stack n) d) exc
              (nvic-act-depth n) (+ d 1))))
    (nvic-update n))
  nil)

(defun nvic-ret-exc (n exc)
  "Return from exception EXC: clear active, pop from active stack, re-pend if level still high."
  (declare (type nvic n) (type u32 exc))
  (when (and (>= exc 2) (< exc +nvic-excs+))
    (setf (aref (nvic-active n) exc) 0)
    (when (and (>= exc 16) (= (aref (nvic-line n) (- exc 16)) 1))
      (setf (aref (nvic-pending n) exc) 1))
    (let ((d (nvic-act-depth n)))
      (declare (type u32 d))
      (when (and (> d 0) (= (aref (nvic-act-stack n) (- d 1)) exc))
        (setf (nvic-act-depth n) (- d 1))))
    (nvic-update n))
  nil)

;;; ---- Register read/write helpers ---------------------------------------------------------------

(defun nvic-ext-bits-read (arr word-idx)
  (declare (type (simple-array u8 (256)) arr) (type u32 word-idx))
  (let ((v 0) (base (+ 16 (ash word-idx 5))))
    (declare (type u32 v base))
    (dotimes (b 32)
      (let ((exc (+ base b)))
        (declare (type u32 exc))
        (when (and (< exc +nvic-excs+) (= (aref arr exc) 1))
          (setq v (logior v (wrap 32 (ash 1 b)))))))
    v))

(defun nvic-ext-bits-write (n arr word-idx bits val)
  (declare (type nvic n) (type (simple-array u8 (256)) arr) (type u32 word-idx bits val))
  (let ((base (+ 16 (ash word-idx 5))))
    (declare (type u32 base))
    (dotimes (b 32)
      (let ((exc (+ base b)))
        (declare (type u32 exc))
        (when (and (< exc +nvic-excs+) (logbitp b bits))
          (setf (aref arr exc) val)))))
  (nvic-update n)
  nil)

(defun nvic-ipr-read (n word-idx)
  (declare (type nvic n) (type u32 word-idx))
  (let ((base (+ 16 (ash word-idx 2))))
    (declare (type u32 base))
    (logior (aref (nvic-prio n) base)
            (ash (aref (nvic-prio n) (+ base 1)) 8)
            (ash (aref (nvic-prio n) (+ base 2)) 16)
            (wrap 32 (ash (aref (nvic-prio n) (+ base 3)) 24)))))

(defun nvic-ipr-write (n word-idx written mask)
  (declare (type nvic n) (type u32 word-idx written mask))
  (let ((base (+ 16 (ash word-idx 2))))
    (declare (type u32 base))
    (dotimes (k 4)
      (when (logbitp (ash k 3) mask)
        (setf (aref (nvic-prio n) (+ base k)) (ldb (byte 8 (ash k 3)) written))))
    (nvic-update n))
  nil)

(defun nvic-shpr-read (n base)
  (declare (type nvic n) (type u32 base))
  (logior (aref (nvic-prio n) base)
          (ash (aref (nvic-prio n) (+ base 1)) 8)
          (ash (aref (nvic-prio n) (+ base 2)) 16)
          (wrap 32 (ash (aref (nvic-prio n) (+ base 3)) 24))))

(defun nvic-shpr-write (n base written mask)
  (declare (type nvic n) (type u32 base written mask))
  (dotimes (k 4)
    (let ((exc (+ base k)))
      (declare (type u32 exc))
      (when (and (logbitp (ash k 3) mask)
                 (or (= exc +exc-memmanage+) (= exc +exc-busfault+) (= exc +exc-usagefault+)
                     (= exc +exc-svcall+) (= exc +exc-debugmon+) (= exc +exc-pendsv+) (= exc +exc-systick+)))
        (setf (aref (nvic-prio n) exc) (ldb (byte 8 (ash k 3)) written)))))
  (nvic-update n)
  nil)

(defun nvic-icsr-read (n)
  (declare (type nvic n))
  (let* ((d (nvic-act-depth n))
         (vectactive (if (> d 0) (aref (nvic-act-stack n) (- d 1)) 0))
         (rettobase (if (<= d 1) (ash 1 11) 0))
         (vectpend (nvic-highest-pending n))
         (isrpend 0))
    (declare (type u32 d vectactive rettobase vectpend isrpend))
    (dotimes (k +nvic-irqs+)
      (when (= (aref (nvic-pending n) (+ 16 k)) 1)
        (setq isrpend (ash 1 22))))
    (logior (logand vectactive #x1FF)
            rettobase
            (ash (logand vectpend #x1FF) 12)
            isrpend
            (if (= (aref (nvic-pending n) +exc-systick+) 1) (ash 1 26) 0)
            (if (= (aref (nvic-pending n) +exc-pendsv+) 1) (ash 1 28) 0)
            (if (= (aref (nvic-pending n) +exc-nmi+) 1) (wrap 32 (ash 1 31)) 0))))

(defun nvic-icsr-write (n written)
  (declare (type nvic n) (type u32 written))
  (when (logbitp 25 written) (setf (aref (nvic-pending n) +exc-systick+) 0))
  (when (logbitp 26 written) (setf (aref (nvic-pending n) +exc-systick+) 1))
  (when (logbitp 27 written) (setf (aref (nvic-pending n) +exc-pendsv+) 0))
  (when (logbitp 28 written) (setf (aref (nvic-pending n) +exc-pendsv+) 1))
  (when (logbitp 31 written) (setf (aref (nvic-pending n) +exc-nmi+) 1))
  (nvic-update n)
  nil)

(defun nvic-aircr-write (n written mask)
  (declare (type nvic n) (type u32 written mask))
  (when (and (= (logand mask #xFFFF0000) #xFFFF0000)
             (= (ldb (byte 16 16) written) #x05FA))
    (when (logbitp 8 mask)
      (setf (nvic-prigroup n) (ldb (byte 3 8) written)))
    (when (and (logbitp 2 mask) (logbitp 2 written))
      (setf (nvic-sysresetreq n) 1))
    (nvic-update n))
  nil)

(defun nvic-shcsr-read (n)
  (declare (type nvic n))
  (logior (if (= (aref (nvic-active n) +exc-memmanage+) 1) (ash 1 0) 0)
          (if (= (aref (nvic-active n) +exc-busfault+) 1) (ash 1 1) 0)
          (if (= (aref (nvic-active n) +exc-usagefault+) 1) (ash 1 3) 0)
          (if (= (aref (nvic-active n) +exc-svcall+) 1) (ash 1 7) 0)
          (if (= (aref (nvic-active n) +exc-debugmon+) 1) (ash 1 8) 0)
          (if (= (aref (nvic-active n) +exc-pendsv+) 1) (ash 1 10) 0)
          (if (= (aref (nvic-active n) +exc-systick+) 1) (ash 1 11) 0)
          (if (= (aref (nvic-pending n) +exc-usagefault+) 1) (ash 1 12) 0)
          (if (= (aref (nvic-pending n) +exc-memmanage+) 1) (ash 1 13) 0)
          (if (= (aref (nvic-pending n) +exc-busfault+) 1) (ash 1 14) 0)
          (if (= (aref (nvic-pending n) +exc-svcall+) 1) (ash 1 15) 0)
          (logand (nvic-shcsr-en n) #x70000)))

(defun nvic-shcsr-write (n written mask)
  (declare (type nvic n) (type u32 written mask))
  (let ((val (dev-merge (nvic-shcsr-read n) written mask)))
    (declare (type u32 val))
    (setf (aref (nvic-active n) +exc-memmanage+) (ldb (byte 1 0) val)
          (aref (nvic-active n) +exc-busfault+) (ldb (byte 1 1) val)
          (aref (nvic-active n) +exc-usagefault+) (ldb (byte 1 3) val)
          (aref (nvic-active n) +exc-svcall+) (ldb (byte 1 7) val)
          (aref (nvic-active n) +exc-debugmon+) (ldb (byte 1 8) val)
          (aref (nvic-active n) +exc-pendsv+) (ldb (byte 1 10) val)
          (aref (nvic-active n) +exc-systick+) (ldb (byte 1 11) val)
          (aref (nvic-pending n) +exc-usagefault+) (ldb (byte 1 12) val)
          (aref (nvic-pending n) +exc-memmanage+) (ldb (byte 1 13) val)
          (aref (nvic-pending n) +exc-busfault+) (ldb (byte 1 14) val)
          (aref (nvic-pending n) +exc-svcall+) (ldb (byte 1 15) val)
          (nvic-shcsr-en n) (logand val #x70000))
    (nvic-update n))
  nil)

(defun nvic-syst-csr-read (n)
  "Read SYST_CSR: returns current control/status and clears COUNTFLAG (bit 16)."
  (declare (type nvic n))
  (prog1 (nvic-syst-csr n)
    (setf (nvic-syst-csr n) (logand (nvic-syst-csr n) #xFFFEFFFF))))

(defun nvic-syst-csr-write (n written mask)
  (declare (type nvic n) (type u32 written mask))
  (let* ((old (nvic-syst-csr n))
         (val (dev-merge old written mask)))
    (declare (type u32 old val))
    (setf (nvic-syst-csr n) (logior (logand old #x10000) (logand val 7))))
  nil)

(defun nvic-syst-cvr-write (n)
  "Any write to SYST_CVR clears CVR to 0 and clears COUNTFLAG ([ARMV7M] B3.3.5)."
  (declare (type nvic n))
  (setf (nvic-syst-cvr n) 0
        (nvic-syst-csr n) (logand (nvic-syst-csr n) #xFFFEFFFF))
  nil)

(defdevice nvic :size #x1000 :width 32 :order :le :lanes t :state (nvic n :declared t))

(defdevreg nvic ictr       #x004 :access :ro :read 7)
(defdevreg nvic syst-csr   #x010 :keep 0 :read (nvic-syst-csr-read n) :read-acts t
  :write ((nvic-syst-csr-write n written mask)))
(defdevreg nvic syst-rvr   #x014 :place (nvic-syst-rvr n) :reset 0 :keep #x00FFFFFF)
(defdevreg nvic syst-cvr   #x018 :keep 0 :read (nvic-syst-cvr n) :moves t
  :write ((nvic-syst-cvr-write n)))
(defdevreg nvic syst-calib #x01C :access :ro :read (nvic-syst-calib n))

(defdevreg nvic iser (#x100 :count 8) :keep 0 :read (nvic-ext-bits-read (nvic-enable n) i)
  :write ((nvic-ext-bits-write n (nvic-enable n) i written 1)))
(defdevreg nvic icer (#x180 :count 8) :keep 0 :read (nvic-ext-bits-read (nvic-enable n) i)
  :write ((nvic-ext-bits-write n (nvic-enable n) i written 0)))
(defdevreg nvic ispr (#x200 :count 8) :keep 0 :read (nvic-ext-bits-read (nvic-pending n) i)
  :write ((nvic-ext-bits-write n (nvic-pending n) i written 1)))
(defdevreg nvic icpr (#x280 :count 8) :keep 0 :read (nvic-ext-bits-read (nvic-pending n) i)
  :write ((nvic-ext-bits-write n (nvic-pending n) i written 0)))
(defdevreg nvic iabr (#x300 :count 8) :access :ro :read (nvic-ext-bits-read (nvic-active n) i))
(defdevreg nvic ipr  (#x400 :count 60) :keep 0 :read (nvic-ipr-read n i)
  :write ((nvic-ipr-write n i written mask)))

(defdevreg nvic cpuid #xD00 :access :ro :read (nvic-cpuid n))
(defdevreg nvic icsr  #xD04 :keep 0 :read (nvic-icsr-read n) :write ((nvic-icsr-write n written)))
(defdevreg nvic vtor  #xD08 :place (nvic-vtor n) :reset 0 :keep #xFFFFFF80)
(defdevreg nvic aircr #xD0C :keep 0 :read (logior #xFA050000 (ash (logand (nvic-prigroup n) 7) 8))
  :write ((nvic-aircr-write n written mask)))
(defdevreg nvic scr   #xD10 :place (nvic-scr n) :reset 0 :keep #x16)
(defdevreg nvic ccr   #xD14 :place (nvic-ccr n) :reset #x200 :keep #x3F9)
(defdevreg nvic shpr1 #xD18 :keep 0 :read (nvic-shpr-read n 4) :write ((nvic-shpr-write n 4 written mask)))
(defdevreg nvic shpr2 #xD1C :keep 0 :read (nvic-shpr-read n 8) :write ((nvic-shpr-write n 8 written mask)))
(defdevreg nvic shpr3 #xD20 :keep 0 :read (nvic-shpr-read n 12) :write ((nvic-shpr-write n 12 written mask)))
(defdevreg nvic shcsr #xD24 :keep 0 :read (nvic-shcsr-read n) :write ((nvic-shcsr-write n written mask)))
(defdevreg nvic stir  #xF00 :access :wo :keep 0
  :write ((let ((irq (logand written #x1FF)))
            (declare (type u32 irq))
            (when (< irq +nvic-irqs+)
              (setf (aref (nvic-pending n) (+ 16 irq)) 1)
              (nvic-update n)))))

(define-device-access nvic)

(defun nvic-reset (n)
  (declare (type nvic n))
  (dev-reset n)
  (nvic-registers-reset n)
  (dotimes (e +nvic-excs+)
    (setf (aref (nvic-enable n) e) 0
          (aref (nvic-pending n) e) 0
          (aref (nvic-active n) e) 0
          (aref (nvic-prio n) e) 0))
  (dotimes (k +nvic-irqs+) (setf (aref (nvic-line n) k) 0))
  (dotimes (k +nvic-stack+) (setf (aref (nvic-act-stack n) k) 0))
  (setf (nvic-act-depth n) 0
        (nvic-syst-csr n) 0
        (nvic-syst-cvr n) 0
        (nvic-prigroup n) 0
        (nvic-sysresetreq n) 0
        (nvic-shcsr-en n) 0)
  nil)

(defun nvic-set-irq (n irq level)
  "Drive external interrupt IRQ (0..239) to LEVEL (0 or 1)."
  (declare (type nvic n) (type u32 irq level))
  (when (< irq +nvic-irqs+)
    (let ((was (aref (nvic-line n) irq))
          (now (if (/= level 0) 1 0)))
      (declare (type u8 was now))
      (setf (aref (nvic-line n) irq) now)
      (when (and (= was 0) (= now 1))
        (setf (aref (nvic-pending n) (+ 16 irq)) 1)
        (nvic-update n))))
  nil)

(defun nvic-set-exc-pending (n exc)
  "Pend system or external exception EXC (2..255)."
  (declare (type nvic n) (type u32 exc))
  (when (and (>= exc 2) (< exc +nvic-excs+))
    (setf (aref (nvic-pending n) exc) 1)
    (nvic-update n))
  nil)

(defun nvic-systick-tick (n cycles)
  "Advance SysTick by CYCLES of its clock while ENABLE=1."
  (declare (type nvic n) (type u32 cycles))
  (when (and (logbitp 0 (nvic-syst-csr n)) (> cycles 0))
    (let ((rvr (nvic-syst-rvr n))
          (cvr (nvic-syst-cvr n)))
      (declare (type u32 rvr cvr))
      (when (> rvr 0)
        (let ((left cycles))
          (declare (type u32 left))
          (when (= cvr 0)
            (setq cvr rvr left (- left 1)))
          (if (> cvr left)
              (setf (nvic-syst-cvr n) (- cvr left))
              (let* ((rem (- left cvr))
                     (period (+ rvr 1))
                     (m (mod rem period))
                     (new-cvr (if (= m 0) 0 (- period m))))
                (declare (type u32 rem period m new-cvr))
                (setf (nvic-syst-cvr n) new-cvr
                      (nvic-syst-csr n) (logior (nvic-syst-csr n) #x10000))
                (when (logbitp 1 (nvic-syst-csr n))
                  (setf (aref (nvic-pending n) +exc-systick+) 1)
                  (nvic-update n))))))))
  nil)

(defun nvic-sysresetreq-p (n)
  (declare (type nvic n))
  (/= (nvic-sysresetreq n) 0))
