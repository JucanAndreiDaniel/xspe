;;;; ape.lisp - the T210's Audio Processing Engine as its two masters see it: AMISC, the AMC's EVP and ARAM, the AGIC, the ADSP's private peripherals.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The APE ([T210TRM] 23, its map 2.2 Table 2) holds the ADSP, a Cortex-A9 (sys/nx/adsp runs it), and the
;;;; blocks it shares with the CCPLEX at 702C_0000h-702F_FFFFh. Both masters reach that window: the CCPLEX
;;;; through the AAS (23.1.10: every access secure), the ADSP directly. What is described here:
;;;;
;;;;   AMISC  702E_C000h  (23.1.9, 23.3.21) the ADSP's configuration (PERIPHBASE 8h, L2_REGFILEBASE 10h),
;;;;                      ADSP_STATUS (14h), the shared semaphores (SHRD_SMP_STA 1Ch, its SET 20h and CLR
;;;;                      24h), the arbitrated semaphores (the CPU's 28h-30h, the ADSP's 34h-3Ch, the
;;;;                      requests pending 40h, 44h), the TSC (48h, the high word then the low one, DEBUG 4Ch
;;;;                      telling which comes next) and the four mailboxes SHRD_MBOX (58h-64h: TAG 31, DATA
;;;;                      30:0)
;;;;   AMC    702E_F000h  (23.1.6, 23.3.12) the EVP's vectors (700h-71Ch) and their addresses (720h-73Ch),
;;;;                      which the ADSP fetches at its address 0 ("LOVEC", 23.2.1.5); the 64 KiB ARAM, which
;;;;                      the ADSP sees at 0040_0000h and the CCPLEX through APERTURE_DATA (800h-FFFh, the
;;;;                      2 KiB at APERTURE_BASE's 20:11)
;;;;   AGIC   702F_8000h  (23.1.8) a GIC-400 (dev/irq/gic) with two CPU interfaces: 0 the CCPLEX's, 1 the ADSP's;
;;;;                      its distributor at 702F_9000h and CPU interface at 702F_A000h ([LINUXDT] tegra210.dtsi,
;;;;                      the agic node's reg). Its SPIs (23.1.8.1, Table 117): the mailboxes full (32-35:
;;;;                      SHRD_MBOX n's TAG set) and empty (36-39: TAG clear), the ADSP in WFI (84). Interface 0's
;;;;                      IRQ goes to the CCPLEX's GIC as APE_INT1, SPI 102 (interrupt 134, which audio waits
;;;;                      on), its FIQ as APE_INT0, SPI 103 ([T210TRM] 3.2, the interrupt table)
;;;;
;;;; and, at the ADSP's addresses alone (APE-PERIPH-READ, -WRITE: sys/nx/adsp), its Cortex-A9 MPCore private
;;;; region at PERIPHBASE (0C0_0000h: [A9MPTRM] 1.5): the SCU (0h-FCh, its registers kept), the A9's own
;;;; interrupt controller (a GIC, CPU interface at 100h, distributor at 1000h: [T210TRM] 23.3.20), the global
;;;; timer (200h) and the private timer and watchdog (600h); and the PL310 L2 cache controller at
;;;; L2_REGFILEBASE (0C0_2000h: [PL310TRM] 3.3), whose maintenance completes at once (no cache is modelled).
;;;; The A9's legacy nIRQ and nFIQ inputs (its interrupts 31 and 28, [A9MPTRM] 3.3) carry the AGIC's interface
;;;; 1; the timers are interrupts 27 (global), 29 (private) and 30 (watchdog). With the A9's CPU interface
;;;; disabled, the legacy lines reach the core directly (the bypass, [A9MPTRM] 3.3.8 *unverified*).
;;;;
;;;; The rest of the APE (AHUB, ADMA, the bridges) holds what is written (the SoC's plain registers).

(in-package :sys.nx.soc)

(declaim (type dev *amisc* *amc* *adma* *adsp-scu* *pl310*) (type gic *agic* *adsp-gic*)
         (type (simple-array (unsigned-byte 8) (65536)) *aram*)
         (type u32 *ape-sema-owner* *ape-sema-cpu-req* *ape-sema-adsp-req* *ape-lines* *ape-tsc-lo*
               *ape-adsp-wfi* *ape-out*))
(defparameter *amisc* (make-dev))
(defparameter *amc* (make-dev))
(defparameter *adma* (make-dev))         ; T210 ADMA (702E_2000h..702E_3FFFh)
(defparameter *agic* (make-gic))
(defparameter *adsp-gic* (make-gic))
(defparameter *adsp-scu* (make-dev))     ; the private region's SCU (0h-FCh) and timers (200h-6FFh), by offset
(defparameter *pl310* (make-dev))
(defparameter *aram* (make-array 65536 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ape-sema-owner* 0)        ; the arbitrated semaphores: 2 bits each (0 free, 1 the CPU, 2 the ADSP)
(defparameter *ape-sema-cpu-req* 0)      ; the requests pending, a bit each
(defparameter *ape-sema-adsp-req* 0)
(defparameter *ape-lines* 0)             ; the AGIC's SPI inputs 32-63 as last told
(defparameter *ape-tsc-lo* 0)            ; the TSC's low word, kept at the high word's read
(defparameter *ape-adsp-wfi* 0)          ; 1: the ADSP waits for an interrupt (the ADSP's step sets it)
(defparameter *ape-out* 0)               ; the AGIC's interface 0 outputs as last told (IRQ 1, FIQ 2)

(defun ape-reset ()
  "the APE at reset ([T210TRM] 23.3.21: AMISC's reset values)"
  (dev-reset *amisc*) (dev-reset *amc*) (dev-reset *adma*) (dev-reset *adsp-scu*) (dev-reset *pl310*)
  (gic-reset *agic*) (gic-reset *adsp-gic*)
  (dotimes (i 65536) (setf (aref *aram* i) 0))
  (setf (dev-reg *amisc* #x04) #xE0800000 (dev-reg *amisc* #x08) #x00C00000 (dev-reg *amisc* #x0C) #x02000000
        (dev-reg *amisc* #x10) #x00C02000 (dev-reg *amisc* #x50) #x80000000 (dev-reg *amisc* #x54) #x7F800000
        (dev-reg *amc* #x08) #xF)
  ;; the PL310's ID (r3p3) and type (128 KiB, 8 ways, 32-byte lines) *(unverified: [PL310TRM] 3.3.1-2 from memory)*
  (setf (dev-reg *pl310* 0) #x410000C9 (dev-reg *pl310* 4) #x9E440440)
  (setq *ape-sema-owner* 0 *ape-sema-cpu-req* 0 *ape-sema-adsp-req* 0 *ape-lines* 0 *ape-tsc-lo* 0
        *ape-adsp-wfi* 0 *ape-out* 0)
  (ape-lines)
  nil)

;;; ---- the lines ----------------------------------------------------------------------------------

(defun ape-lines ()
  "the AGIC's inputs from AMISC and the ADSP; its interface 0's outputs to the CCPLEX's GIC (SPIs 102, 103)"
  (let ((v 0))
    (dotimes (n 4)
      (if (logbitp 31 (dev-reg *amisc* (+ #x58 (* 4 n))))
          (setq v (logior v (ash 1 n)))
          (setq v (logior v (ash 1 (+ 4 n))))))
    (unless (= v *ape-lines*)
      (dotimes (k 8)
        (unless (= (ldb (byte 1 k) v) (ldb (byte 1 k) *ape-lines*))
          (gic-spi *agic* (+ 32 32 k) (ldb (byte 1 k) v))))
      (setq *ape-lines* v)))
  (let ((o (logior (gic-irq *agic* 0) (ash (gic-fiq *agic* 0) 1))))
    (unless (= o *ape-out*)
      (unless (= (logand o 1) (logand *ape-out* 1)) (gic-spi *gic* (+ 32 102) (logand o 1)))
      (unless (= (logand o 2) (logand *ape-out* 2)) (gic-spi *gic* (+ 32 103) (ash o -1)))
      (setq *ape-out* o)))
  nil)

(defun ape-adsp-wfi (w)
  "the ADSP's STANDBYWFI (AGIC's interrupt 84) at W"
  (declare (type u32 w))
  (unless (= w *ape-adsp-wfi*)
    (setq *ape-adsp-wfi* w)
    (gic-spi *agic* (+ 32 84) w)
    (ape-lines))
  nil)

;;; ---- AMISC ----------------------------------------------------------------------------------------

(defun ape-sema-get (side bits)
  "SIDE (1 the CPU, 2 the ADSP) asks the arbitrated semaphores BITS: each free one granted, the others pending"
  (declare (type u32 side bits))
  (dotimes (k 8)
    (when (logbitp k bits)
      (let ((o (ldb (byte 2 (* 2 k)) *ape-sema-owner*)))
        (cond ((= o 0) (setq *ape-sema-owner* (dpb side (byte 2 (* 2 k)) *ape-sema-owner*)))
              ((= o side) nil)
              ((= side 1) (setq *ape-sema-cpu-req* (logior *ape-sema-cpu-req* (ash 1 k))))
              (t (setq *ape-sema-adsp-req* (logior *ape-sema-adsp-req* (ash 1 k)))))))))

(defun ape-sema-put (side bits)
  "SIDE gives back the semaphores BITS it holds: each to the other side if it waits"
  (declare (type u32 side bits))
  (dotimes (k 8)
    (when (and (logbitp k bits) (= (ldb (byte 2 (* 2 k)) *ape-sema-owner*) side))
      (let ((other (if (= side 1) 2 1)))
        (if (logbitp k (if (= other 1) *ape-sema-cpu-req* *ape-sema-adsp-req*))
            (progn (setq *ape-sema-owner* (dpb other (byte 2 (* 2 k)) *ape-sema-owner*))
                   (if (= other 1)
                       (setq *ape-sema-cpu-req* (logand *ape-sema-cpu-req* (lognot (ash 1 k))))
                       (setq *ape-sema-adsp-req* (logand *ape-sema-adsp-req* (lognot (ash 1 k))))))
            (setq *ape-sema-owner* (dpb 0 (byte 2 (* 2 k)) *ape-sema-owner*)))))))

(defun ape-sema-held (side)
  (declare (type u32 side))
  (let ((v 0))
    (dotimes (k 8) (when (= (ldb (byte 2 (* 2 k)) *ape-sema-owner*) side) (setq v (logior v (ash 1 k)))))
    v))

(defun amisc-take-tsc ()
  "the TSC: the high word read first takes the count, the low word after it ([T210TRM] 23.3.21.19-20)"
  (if (logbitp 31 (dev-reg *amisc* #x4C))
      (progn (dev-clear-bits *amisc* #x4C #x80000000) *ape-tsc-lo*)
      (let ((c (soc-counter)))
        (dev-set-bits *amisc* #x4C #x80000000)
        (setq *ape-tsc-lo* (ldb (byte 32 0) c))
        (ldb (byte 24 32) c))))

(defun amisc-mbox-written (n)
  "mailbox N written: said, and the AGIC's lines told"
  (declare (type u32 n))
  (if (= *ape-master* 1)
      (say 2 "nx soc: APE mailbox " (udec n) " <- " (hex (dev-reg *amisc* (+ #x58 (* 4 n))) 8) " by the ADSP")
      (say 2 "nx soc: APE mailbox " (udec n) " <- " (hex (dev-reg *amisc* (+ #x58 (* 4 n))) 8) " by the CPU"))
  (ape-lines))

(defdevice amisc :size #x800 :order :le :lanes t :aligned t
  :rest (dev-reg *amisc* off) :rest-write ((dev-store *amisc* off v mask)))

;; ADSP_STATUS: L2_IDLE, L2_CLKSTOPPED, and the ADSP in WFI
(defdevreg amisc adsp-status      #x14 :access :ro :read (logior #x80000000 (ash *ape-adsp-wfi* 30)))
(defdevreg amisc shrd-smp-set-r   #x20 :access :ro :read 0)
(defdevreg amisc shrd-smp-set     #x20 :access :wo :keep 0 :write ((dev-set-bits *amisc* #x1C (logand v mask #xFF))))
(defdevreg amisc shrd-smp-clr-r   #x24 :access :ro :read 0)
(defdevreg amisc shrd-smp-clr     #x24 :access :wo :keep 0 :write ((dev-clear-bits *amisc* #x1C (logand v mask #xFF))))
;; the arbitrated semaphores: the CPU's status, get and put, then the ADSP's
(defdevreg amisc arb-smp-cpu-status  #x28 :access :ro :read (ape-sema-held 1))
(defdevreg amisc arb-smp-cpu-get-r   #x2C :access :ro :read 0)
(defdevreg amisc arb-smp-cpu-get     #x2C :access :wo :keep 0 :write ((ape-sema-get 1 (logand v mask #xFF))))
(defdevreg amisc arb-smp-cpu-put-r   #x30 :access :ro :read 0)
(defdevreg amisc arb-smp-cpu-put     #x30 :access :wo :keep 0 :write ((ape-sema-put 1 (logand v mask #xFF))))
(defdevreg amisc arb-smp-adsp-status #x34 :access :ro :read (ape-sema-held 2))
(defdevreg amisc arb-smp-adsp-get-r  #x38 :access :ro :read 0)
(defdevreg amisc arb-smp-adsp-get    #x38 :access :wo :keep 0 :write ((ape-sema-get 2 (logand v mask #xFF))))
(defdevreg amisc arb-smp-adsp-put-r  #x3C :access :ro :read 0)
(defdevreg amisc arb-smp-adsp-put    #x3C :access :wo :keep 0 :write ((ape-sema-put 2 (logand v mask #xFF))))
(defdevreg amisc arb-smp-adsp-req #x40 :access :ro :read *ape-sema-adsp-req*)
(defdevreg amisc arb-smp-cpu-req  #x44 :access :ro :read *ape-sema-cpu-req*)
(defdevreg amisc tsc              #x48 :access :ro :read-acts t :moves t :read (amisc-take-tsc))
(defdevreg amisc tsc-debug        #x4C :access :ro :place (dev-reg *amisc* #x4C))
(defdevreg amisc shrd-mbox        (#x58 :count 4 :stride 4) :place (dev-reg *amisc* (+ #x58 (* 4 I)))
  :write ((amisc-mbox-written I)))
(define-device-access amisc :read amisc-read :write amisc-write :reset amisc-registers-reset)

;;; ---- AMC: the EVP, ARAM ------------------------------------------------------------------------------

(defun aram-read32 (a)
  (declare (type u32 a))
  (let ((o (logand a #xFFFC)))
    (logior (aref *aram* o) (ash (aref *aram* (+ o 1)) 8) (ash (aref *aram* (+ o 2)) 16)
            (wrap 32 (ash (aref *aram* (+ o 3)) 24)))))

(defun aram-write32 (a v mask)
  (declare (type u32 a v mask))
  (let ((o (logand a #xFFFC)))
    (dotimes (k 4)
      (when (logbitp (* 8 k) mask) (setf (aref *aram* (+ o k)) (ldb (byte 8 (* 8 k)) v))))))

(defun amc-aperture (off)
  "the ARAM offset APERTURE_DATA's byte OFF (800h-FFFh) reaches: APERTURE_BASE's 20:11 the window's base"
  (declare (type u32 off))
  (+ (logand (dev-reg *amc* #x28) #x1FF800) (- off #x800)))

;; AMC: INT_CLEAR clears INT_STATUS (4h); APERTURE_DATA (800h-FFFh) is ARAM, the rest registers kept
(defdevice amc :size #x1000 :order :le :lanes t :aligned t
  :rest (dev-reg *amc* off) :rest-write ((dev-store *amc* off v mask)))

(defdevreg amc int-status       #x04 :access :ro :place (dev-reg *amc* #x04))
(defdevreg amc int-clear        #x10 :access :wo :keep 0 :write ((dev-clear-bits *amc* 4 (logand v mask))))
(defdevreg amc error-addr       #x14 :access :ro :place (dev-reg *amc* #x14))
(define-device-access amc :read amc-register-read :write amc-register-write :reset amc-registers-reset)

(defun amc-read (off)
  (declare (type u32 off))
  (if (>= off #x800) (aram-read32 (amc-aperture off)) (amc-register-read off)))

(defun amc-write (off v mask)
  (declare (type u32 off v mask))
  (if (>= off #x800)
      (aram-write32 (amc-aperture off) v mask)
      (amc-register-write off v mask))
  nil)

;;; ---- ADMA --------------------------------------------------------------------------------------------

;; T210 ADMA (702E_2000h..702E_3FFFh): 22 channels (0..21, stride 80h) and the global registers at C00h..C3Fh
;; (UNVERIFIED live boot): per channel soft reset and INT_SET/CLEAR kept in step with GLOBAL_INT_STATUS (C20h), a global
;; soft reset and INT_SET/CLEAR
(defun adma-ch-reset (ch v)
  (declare (type u32 ch v))
  (when (logbitp 0 v)
    (dev-clear-bits *adma* (ash ch 7) 1)
    (dev-clear-bits *adma* (+ (ash ch 7) #x10) 1)
    (dev-clear-bits *adma* #xC20 (ash 1 ch))))

(defun adma-ch-int (ch on v)
  "channel CH's INT_SET (ON 1) or INT_CLEAR (ON 0)"
  (declare (type u32 ch on v))
  (when (logbitp 0 v)
    (if (= on 1)
        (progn (dev-set-bits *adma* (+ (ash ch 7) #x10) 1) (dev-set-bits *adma* #xC20 (ash 1 ch)))
        (progn (dev-clear-bits *adma* (+ (ash ch 7) #x10) 1) (dev-clear-bits *adma* #xC20 (ash 1 ch))))))

(defun adma-global-int (on bits)
  "GLOBAL_INT_SET (ON 1) or CLEAR (ON 0) of the channels in BITS"
  (declare (type u32 on bits))
  (when (/= bits 0)
    (if (= on 1) (dev-set-bits *adma* #xC20 bits) (dev-clear-bits *adma* #xC20 bits))
    (dotimes (ch 22)
      (when (logbitp ch bits)
        (if (= on 1) (dev-set-bits *adma* (+ (ash ch 7) #x10) 1) (dev-clear-bits *adma* (+ (ash ch 7) #x10) 1))))))

(defdevice adma :size #x4000 :order :le :lanes t :aligned t
  :rest (dev-reg *adma* off) :rest-write ((dev-store *adma* off v mask)))

(defdevreg adma ch-soft-reset-r  (#x04 :count 22 :stride #x80) :access :ro :read 0)
(defdevreg adma ch-soft-reset    (#x04 :count 22 :stride #x80) :access :wo :keep 0 :write ((adma-ch-reset I (logand v mask))))
(defdevreg adma ch-status        (#x0C :count 22 :stride #x80) :access :ro :read (logand (dev-reg *adma* (* #x80 I)) 1))
(defdevreg adma ch-int-status    (#x10 :count 22 :stride #x80) :access :ro :place (dev-reg *adma* (+ #x10 (* #x80 I))))
(defdevreg adma ch-int-set-r     (#x14 :count 22 :stride #x80) :access :ro :read 0)
(defdevreg adma ch-int-set       (#x14 :count 22 :stride #x80) :access :wo :keep 0 :write ((adma-ch-int I 1 (logand v mask))))
(defdevreg adma ch-int-clear-r   (#x18 :count 22 :stride #x80) :access :ro :read 0)
(defdevreg adma ch-int-clear     (#x18 :count 22 :stride #x80) :access :wo :keep 0 :write ((adma-ch-int I 0 (logand v mask))))
(defdevreg adma ch-transfer-status (#x48 :count 22 :stride #x80) :access :ro :place (dev-reg *adma* (+ #x48 (* #x80 I))))
(defdevreg adma global-soft-reset-r #xC04 :access :ro :read 0)
(defdevreg adma global-soft-reset   #xC04 :access :wo :keep 0 :write ((when (logbitp 0 (logand v mask)) (dev-reset *adma*))))
(defdevreg adma global-int-mask-r   #xC10 :access :ro :read 0)
(defdevreg adma global-int-status   #xC20 :access :ro :place (dev-reg *adma* #xC20) :read (logand (dev-reg *adma* #xC20) #x3FFFFF))
(defdevreg adma global-int-set-r    #xC28 :access :ro :read 0)
(defdevreg adma global-int-set      #xC28 :access :wo :keep 0 :write ((adma-global-int 1 (logand v mask #x3FFFFF))))
(defdevreg adma global-int-clear-r  #xC2C :access :ro :read 0)
(defdevreg adma global-int-clear    #xC2C :access :wo :keep 0 :write ((adma-global-int 0 (logand v mask #x3FFFFF))))
(define-device-access adma :read adma-read :write adma-write :reset adma-registers-reset)

;;; ---- the window ---------------------------------------------------------------------------------------

(defun ape-read32 (w)
  "the APE's word at W (702C_0000h-702F_FFFFh), read by *APE-MASTER* (0 the CCPLEX, 1 the ADSP)"
  (declare (type u64 w))
  (cond ((and (>= w #x702E2000) (< w #x702E4000)) (adma-read (logand w #x1FFF)))
        ((and (>= w #x702EC000) (< w #x702EC800)) (amisc-read (logand w #x7FF)))
        ((and (>= w #x702EF000) (< w #x702F0000)) (amc-read (logand w #xFFF)))
        ((and (>= w #x702F9000) (< w #x702FA000)) (gic-dist-read *agic* *ape-master* 0 (logand w #xFFF)))
        ((and (>= w #x702FA000) (< w #x702FC000)) (gic-cpu-read *agic* *ape-master* 0 (logand w #x1FFF)))
        (t (dev-dma-read32 w))))

(defun ape-write32 (w v mask)
  (declare (type u64 w) (type u32 v mask))
  (cond ((and (>= w #x702E2000) (< w #x702E4000)) (adma-write (logand w #x1FFF) v mask))
        ((and (>= w #x702EC000) (< w #x702EC800)) (amisc-write (logand w #x7FF) v mask))
        ((and (>= w #x702EF000) (< w #x702F0000)) (amc-write (logand w #xFFF) v mask))
        ((and (>= w #x702F9000) (< w #x702FA000)) (gic-dist-write *agic* *ape-master* 0 (logand w #xFFF) v mask))
        ((and (>= w #x702FA000) (< w #x702FC000)) (gic-cpu-write *agic* *ape-master* 0 (logand w #x1FFF) v mask))
        (t (dev-dma-write32 w (dev-merge (dev-dma-read32 w) v mask))))
  (ape-lines)
  nil)

;; the reads that change the AGIC (an acknowledge) tell the lines too
(defun ape-read32-lines (w)
  (declare (type u64 w))
  (let ((v (ape-read32 w)))
    (when (and (>= w #x702FA000) (< w #x702FC000)) (ape-lines))
    v))
