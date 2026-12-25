;;;; i440fx.lisp - Intel 82441FX PMC and 82371SB PIIX3 PCI-to-ISA bridge configuration and routing.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 1. Intel 82441FX PMC ([440FX] Section 3.2):
;;;;      - PCI Vendor 8086h, Device 1237h, Rev 02h, Class 060000h (Host Bridge).
;;;;      - 50h..53h  PMCCFG (16-bit), DETURBO (52h), DBC (53h)
;;;;      - 54h..57h  AXC (54h), DRAMC (57h)
;;;;      - 58h..5Fh  DRAMT (58h), PAM0..PAM6 (59h..5Fh): 13 shadow segments
;;;;                  covering 0C0000h..0FFFFFh (bits 0=RE, 1=WE per nibble)
;;;;      - 60h..67h  DRB0..DRB7: DRAM Row Boundary registers (8 MiB units)
;;;;      - 68h       FDHC: Fixed DRAM Hole Control (512K-640K / 15M-16M)
;;;;      - 70h..72h  MTT (70h), CLT (71h), SMRAM (72h, reset 02h):
;;;;                  D_OPEN (6), D_CLS (5), D_LCK (4), G_SMRAME (3), C_BASE_SEG (2:0 = 010b)
;;;;                  Once D_LCK=1, D_OPEN is forced 0 and SMRAM is locked until hard reset.
;;;;      - 90h..93h  ERRCMD (90h), ERRSTS (91h W1C), TRC (93h)
;;;;
;;;; 2. Intel 82371SB PIIX3 PCI-to-ISA Bridge ([PIIX3] Section 4.1, [PIIX3UPD]):
;;;;      - PCI Vendor 8086h, Device 7000h, Rev 00h, Class 060100h (ISA Bridge),
;;;;        Header Type 80h (multi-function).
;;;;      - 4Ch..4Fh  IORT (4Ch), XBCS (4Eh..4Fh, reset 0003h)
;;;;      - 60h..63h  PIRQRC[A:D] (reset 80h each: bit 7=disable, bits 3:0=ISA IRQ)
;;;;      - 64h       SERIRQC; 69h TOM (reset 02h)
;;;;      - 70h..77h  MSTAT, MBDMA
;;;;      - 80h..82h  APICBASE (80h), DLC (82h)
;;;;      - A0h..AFh  SMICNTL, SMIEN, SEE, FTMR, SMIREQ, CTLTMR
;;;;      - ELCR0/ELCR1 (I/O ports 4D0h/4D1h): Edge/Level IRQ control (bits masked per [PIIX3] 4.2).

(in-package :dev.bus.i440fx)

;; PAM routing flags
(defconstant +pam-pci+ 0)
(defconstant +pam-ram-r+ 1)
(defconstant +pam-ram-w+ 2)
(defconstant +pam-ram-rw+ 3)

;; PCI IDs
(defconstant +intel-vid+ #x8086)
(defconstant +pmc-did+ #x1237)
(defconstant +piix3-did+ #x7000)

;;; ==========================================================================================
;;; Part 1: Intel 82441FX PMC (440FX Host Bridge)
;;; ==========================================================================================

(defstruct (i440fx-pmc (:include dev))
  (cfg (make-pci-cfg) :type pci-cfg)
  ;; Declared config words (50h..90h)
  (pmccfg-word 0 :type u32)                 ; 50h: PMCCFG (15:0), DETURBO (23:16), DBC (31:24)
  (dramc-word 0 :type u32)                  ; 54h: AXC (7:0), rsvd, DRAMC (31:24)
  (pam-lo 0 :type u32)                      ; 58h: DRAMT (7:0), PAM0 (15:8), PAM1 (23:16), PAM2 (31:24)
  (pam-hi 0 :type u32)                      ; 5Ch: PAM3 (7:0), PAM4 (15:8), PAM5 (23:16), PAM6 (31:24)
  (drb-lo #x01010101 :type u32)             ; 60h: DRB0..DRB3 (8 MiB units)
  (drb-hi #x01010101 :type u32)             ; 64h: DRB4..DRB7
  (fdhc-word 0 :type u32)                   ; 68h: FDHC (7:0)
  (smram-word #x00020000 :type u32)         ; 70h: MTT (7:0), CLT (15:8), SMRAM (23:16 = 02h)
  (err-word 0 :type u32))                   ; 90h: ERRCMD (7:0), ERRSTS (15:8), rsvd, TRC (31:24)

(defun pmc-smram-byte (p)
  (declare (type i440fx-pmc p))
  (ldb (byte 8 16) (i440fx-pmc-smram-word p)))

(defun pmc-smram-locked-p (p)
  (declare (type i440fx-pmc p))
  (logbitp 4 (pmc-smram-byte p)))

(defun pmc-smram-enabled-p (p)
  (declare (type i440fx-pmc p))
  (logbitp 3 (pmc-smram-byte p)))

(defun pmc-smram-open-p (p)
  (declare (type i440fx-pmc p))
  (let ((s (pmc-smram-byte p)))
    (declare (type u32 s))
    (and (logbitp 3 s) (logbitp 6 s) (not (logbitp 4 s)))))

(defun pmc-smram-closed-p (p)
  (declare (type i440fx-pmc p))
  (let ((s (pmc-smram-byte p)))
    (declare (type u32 s))
    (and (logbitp 3 s) (logbitp 5 s))))

(defun pmc-smram-write (p old v mask)
  "Enforce [440FX] 3.2.19 SMRAM locking: C_BASE_SEG is fixed 010b; D_LCK clears D_OPEN and locks SMRAM."
  (declare (type i440fx-pmc p) (type u32 old v mask))
  (let ((old-sm (ldb (byte 8 16) old))
        (new-sm (ldb (byte 8 16) v)))
    (declare (type u32 old-sm new-sm))
    (when (/= (logand mask #x00FF0000) 0)
      (let ((final-sm
              (if (logbitp 4 old-sm)
                  ;; Already locked: D_LCK, G_SMRAME, D_OPEN cannot change; only D_CLS may be cleared/set per spec
                  (logior (logand old-sm #x5F) (logand new-sm #x20))
                  (let ((s (logior (logand new-sm #x78) #x02))) ; keep C_BASE_SEG = 010b
                    (declare (type u32 s))
                    ;; Setting D_LCK forces D_OPEN=0
                    (if (logbitp 4 s) (logand s (logxor #xFF #x40)) s)))))
        (declare (type u32 final-sm))
        (setf (i440fx-pmc-smram-word p) (dpb final-sm (byte 8 16) v)))))
  nil)

(defun pmc-pam-byte (p idx)
  "Return PAM register byte IDX (0..6)."
  (declare (type i440fx-pmc p) (type u32 idx))
  (case idx
    (0 (ldb (byte 8 8) (i440fx-pmc-pam-lo p)))
    (1 (ldb (byte 8 16) (i440fx-pmc-pam-lo p)))
    (2 (ldb (byte 8 24) (i440fx-pmc-pam-lo p)))
    (3 (ldb (byte 8 0) (i440fx-pmc-pam-hi p)))
    (4 (ldb (byte 8 8) (i440fx-pmc-pam-hi p)))
    (5 (ldb (byte 8 16) (i440fx-pmc-pam-hi p)))
    (6 (ldb (byte 8 24) (i440fx-pmc-pam-hi p)))
    (t 0)))

(defun pmc-pam-decode (p phys-addr)
  "Decode 0C0000h..0FFFFFh shadow attributes -> +PAM-PCI+ (0), +PAM-RAM-R+ (1), +PAM-RAM-W+ (2), or +PAM-RAM-RW+ (3)."
  (declare (type i440fx-pmc p) (type u64 phys-addr))
  (cond ((or (< phys-addr #xC0000) (>= phys-addr #x100000)) +pam-ram-rw+)
        ((>= phys-addr #xF0000)
         (ldb (byte 2 4) (pmc-pam-byte p 0)))               ; PAM0[5:4]: 0F0000h..0FFFFFh
        (t
         ;; 0C0000h..0EFFFFh = 12 segments of 16 KiB across PAM1..PAM6 (low/high nibbles)
         (let* ((seg (wrap 32 (ash (- phys-addr #xC0000) -14)))
                (reg (+ 1 (ash seg -1)))
                (hi (logand seg 1))
                (b (pmc-pam-byte p reg)))
           (declare (type u32 seg reg hi b))
           (if (= hi 1) (ldb (byte 2 4) b) (ldb (byte 2 0) b))))))

(defun pmc-dram-top (p)
  "Top of populated DRAM in bytes from DRB7 (8 MiB units)."
  (declare (type i440fx-pmc p))
  (wrap 64 (* (ldb (byte 8 24) (i440fx-pmc-drb-hi p)) #x800000)))

(defun pmc-set-ram-mb (p mb)
  "Populate DRB0..DRB7 for MB MiB of system DRAM (clamped to 1024 MiB in 8 MiB steps)."
  (declare (type i440fx-pmc p) (type u32 mb))
  (let* ((units (min 128 (max 1 (floor mb 8))))
         (w (logior units (ash units 8) (ash units 16) (ash units 24))))
    (declare (type u32 units w))
    (setf (i440fx-pmc-drb-lo p) w (i440fx-pmc-drb-hi p) w))
  nil)

(defdevice pmc-cfg :size #x100 :width 32 :order :le :lanes t :state (i440fx-pmc p :declared t)
  :rest (pci-cfg-read (i440fx-pmc-cfg p) off)
  :rest-write ((pci-cfg-write (i440fx-pmc-cfg p) off v mask)))

(defdevreg pmc-cfg pmccfg-word #x50)
(defdevreg pmc-cfg dramc-word  #x54)
(defdevreg pmc-cfg pam-lo      #x58)
(defdevreg pmc-cfg pam-hi      #x5C)
(defdevreg pmc-cfg drb-lo      #x60 :reset #x01010101)
(defdevreg pmc-cfg drb-hi      #x64 :reset #x01010101)
(defdevreg pmc-cfg fdhc-word   #x68 :keep #xC0)
(defdevreg pmc-cfg smram-word  #x70 :reset #x00020000
  :write ((pmc-smram-write p old v mask)))
(defdevreg pmc-cfg err-word    #x90
  :fields ((errcmd 0 8) (errsts 8 8 :w1c) (trc 24 8)))

(define-device-access pmc-cfg :read pmc-cfg-read :write pmc-cfg-write :reset pmc-cfg-registers-reset)

(defun i440fx-pmc-reset (p)
  (declare (type i440fx-pmc p))
  (dev-reset p)
  (pmc-cfg-registers-reset p)
  (pci-cfg-init (i440fx-pmc-cfg p) +intel-vid+ +pmc-did+ #x02 #x060000 #x0146)
  (pci-cfg-set (i440fx-pmc-cfg p) #x04 #x02800006 #x0146)    ; MEM+BM on, fast back-to-back capable
  nil)

;;; ==========================================================================================
;;; Part 2: Intel 82371SB PIIX3 PCI-to-ISA Bridge
;;; ==========================================================================================

(defstruct (piix3-isa (:include dev))
  (cfg (make-pci-cfg) :type pci-cfg)
  ;; Declared PIIX3 PCI config words
  (iort-xbcs #x00030000 :type u32)          ; 4Ch: IORT (7:0), XBCS (31:16 = 0003h)
  (pirqrc #x80808080 :type u32)             ; 60h: PIRQRC[A..D] (all disabled at reset)
  (serirqc #x10 :type u32)                  ; 64h: SERIRQC
  (tom-word #x00000200 :type u32)           ; 68h: TOM in bits 15:8 (reset 02h)
  (mstat-word 0 :type u32)                  ; 70h: MSTAT
  (mbdma-word 0 :type u32)                  ; 74h: MBDMA0/1 (31:16)
  (apic-dlc 0 :type u32)                    ; 80h: APICBASE (7:0), DLC (23:16)
  (smicntl 0 :type u32)                     ; A0h: SMICNTL
  (smien 0 :type u32)                       ; A4h: SMIEN
  (see-ftmr 0 :type u32)                    ; A8h: SEE (15:0), FTMR (23:16)
  (smireq-tmr 0 :type u32)                  ; ACh: SMIREQ (15:0), CTLTMR (23:16), CTLTMR2 (31:24)
  ;; Edge/Level Control Registers (I/O ports 4D0h / 4D1h)
  (elcr0 0 :type u8)                        ; IRQ 0..7 (writable mask F8h: IRQs 3,4,5,6,7)
  (elcr1 0 :type u8))                       ; IRQ 8..15 (writable mask DEh: IRQs 9,10,11,12,14,15)

(defdevice piix3-cfg :size #x100 :width 32 :order :le :lanes t :state (piix3-isa p :declared t)
  :rest (pci-cfg-read (piix3-isa-cfg p) off)
  :rest-write ((pci-cfg-write (piix3-isa-cfg p) off v mask)))

(defdevreg piix3-cfg iort-xbcs  #x4C :reset #x00030000)
(defdevreg piix3-cfg pirqrc     #x60 :reset #x80808080)
(defdevreg piix3-cfg serirqc    #x64 :reset #x10 :keep #xFF)
(defdevreg piix3-cfg tom-word   #x68 :reset #x00000200 :keep #x0000FF00)
(defdevreg piix3-cfg mstat-word #x70)
(defdevreg piix3-cfg mbdma-word #x74 :keep #xFFFF0000)
(defdevreg piix3-cfg apic-dlc   #x80 :keep #x00FF00FF)
(defdevreg piix3-cfg smicntl    #xA0 :keep #x00FF)
(defdevreg piix3-cfg smien      #xA4 :keep #xFFFF)
(defdevreg piix3-cfg see-ftmr   #xA8)
(defdevreg piix3-cfg smireq-tmr #xAC)

(define-device-access piix3-cfg :read piix3-cfg-read :write piix3-cfg-write :reset piix3-cfg-registers-reset)

(defdevice piix3-elcr :size 2 :width 8 :state (piix3-isa p :declared t) :rest 0)
(defdevreg piix3-elcr elcr0 0 :keep #xF8)
(defdevreg piix3-elcr elcr1 1 :keep #xDE)

(define-device-access piix3-elcr :read piix3-elcr-read :write piix3-elcr-write :reset piix3-elcr-registers-reset)

(defun piix3-isa-reset (p)
  (declare (type piix3-isa p))
  (dev-reset p)
  (piix3-cfg-registers-reset p)
  (piix3-elcr-registers-reset p)
  (pci-cfg-init (piix3-isa-cfg p) +intel-vid+ +piix3-did+ #x00 #x060100 #x0007)
  (pci-cfg-set (piix3-isa-cfg p) #x04 #x02000007 #x0007)    ; IO+MEM+BM enabled
  (pci-cfg-set (piix3-isa-cfg p) #x0C #x00800000 #x00FF)    ; Header Type 80h (multi-function)
  nil)

(defun piix3-pirq-irq (p pirq-idx)
  "Resolve PIRQ[A..D] (PIRQ-IDX 0..3) to ISA IRQ (0..15), or #xFF when disabled (bit 7 set)."
  (declare (type piix3-isa p) (type u32 pirq-idx))
  (let ((b (ldb (byte 8 (* 8 (logand pirq-idx 3))) (piix3-isa-pirqrc p))))
    (declare (type u32 b))
    (if (logbitp 7 b) #xFF (logand b #x0F))))

(defun piix3-slot-pirq (slot pin)
  "Standard 440FX/PIIX3 PCI slot swizzle: PIN (0=INTA..3=INTD) on SLOT -> PIRQ index 0..3."
  (declare (type u32 slot pin))
  (logand (+ slot pin -1) 3))

(defun piix3-irq-level-p (p irq)
  "1 when ISA IRQ (0..15) is configured level-triggered in ELCR, 0 for edge-triggered."
  (declare (type piix3-isa p) (type u32 irq))
  (cond ((< irq 8) (if (logbitp irq (piix3-isa-elcr0 p)) 1 0))
        ((< irq 16) (if (logbitp (- irq 8) (piix3-isa-elcr1 p)) 1 0))
        (t 0)))
