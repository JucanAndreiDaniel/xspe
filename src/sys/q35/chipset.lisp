;;;; chipset.lisp - the Q35 chipset's own PCI functions: the MCH (00:00.0), ICH9's LPC bridge (00:1F.0) and SMBus (00:1F.3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each is a function of the attach interface (attach.lisp) with src/dev/bus/pci's
;;;; type 0 header; the registers past the header that the firmware writes
;;;; are kept in its words (pci-cfg-set marks them writable) and acted on
;;;; after a write. IDs and values are QEMU 11.1.2's ([QEMU-Q35] runs: info
;;;; pci, the configuration writes SeaBIOS makes), the registers' meanings
;;;; [Q35] and [ICH9] *unverified*:
;;;;
;;;;   MCH 8086:29C0, class 060000, subsystem 1AF4:1100
;;;;     60h PCIEXBAR (64 bits): bit 0 enable, 2:1 the size (0: 256 MiB),
;;;;         35:28 the base: the ECAM window (board.lisp)
;;;;     90h-96h PAM0-PAM6 (mem.lisp)
;;;;     9Dh SMRAMC: bit 6 D_OPEN, 3 G_SMRAME, 2:0 C_BASE_SEG (2: A0000h):
;;;;         SMRAM at A0000h-BFFFFh (mem.lisp); 9Eh ESMRAMC kept (no TSEG)
;;;;   LPC 8086:2918, class 060100, revision 02h
;;;;     40h PMBASE: bits 15:7 the ACPI PM block's I/O base (bit 0 reads 1)
;;;;     44h ACPI_CNTL: bit 7 the block decoded, 2:0 the SCI's IRQ (0: 9)
;;;;     60h-63h PIRQA-D_ROUT, 68h-6Bh PIRQE-H_ROUT: bit 7 the PIRQ not
;;;;         routed to the 8259s, 3:0 its IRQ
;;;;     F0h RCBA: bits 31:14 the root complex register block, bit 0 enable
;;;;   SMBus 8086:2930, class 0C0500, revision 02h
;;;;     20h BAR4: 64 bytes of I/O, the host controller; 40h HOSTC: bit 0
;;;;     HST_EN. The host controller answers every transaction with no
;;;;     device (HST_STS's DEV_ERR): no SPD or other SMBus device is
;;;;     described.

(in-package :sys.q35)

(declaim (type pci-cfg *mch-cfg* *lpc-cfg* *smb-cfg*)
         (type (simple-array u32 (4096)) *rcrb*)
         (type u32 *smb-sts*))
(defparameter *mch-cfg* (make-pci-cfg))
(defparameter *lpc-cfg* (make-pci-cfg))
(defparameter *smb-cfg* (make-pci-cfg))
(defparameter *rcrb* (make-array 4096 :element-type 'u32 :initial-element 0))
(defparameter *smb-sts* 0)

(defun cfg-byte (c off) (declare (type pci-cfg c) (type u32 off)) (ldb (byte 8 (* 8 (logand off 3))) (pci-cfg-word c (ash off -2))))

;;; ---- the MCH ------------------------------------------------------------------------------------

(define-q35-pci mch :dev 0 :fn 0)

(defun mch-reset ()
  (let ((c *mch-cfg*))
    (pci-cfg-init c #x8086 #x29C0 0 #x060000 #x0006)
    (pci-cfg-subsystem c #x1AF4 #x1100)
    (pci-cfg-set c #x60 0 #xF0000007)          ; PCIEXBAR, low half
    (pci-cfg-set c #x64 0 #x0000000F)          ; high half: base bits 35:32
    (pci-cfg-set c #x90 0 #xFFFFFF30)          ; PAM0 (its high nibble), PAM1-3
    (pci-cfg-set c #x94 0 #x00FFFFFF)          ; PAM4-6
    (pci-cfg-set c #x9C #x00380200 #x00FF7800) ; SMRAMC 02h, ESMRAMC 38h ([Q35] defaults *unverified*)
    (pci-cfg-set c #xB0 (ash *ram-top* -16) 0))  ; TOLUD-like: RAM's top in 64 KiB (read only here)
  (dotimes (i 7) (pam-set i 0))
  nil)

(defun mch-cfg-read (off) (declare (type u32 off)) (pci-cfg-read *mch-cfg* (logand off #xFFC)))
(defun mch-line () 0)

(defun mch-cfg-write (off v mask)
  (declare (type u32 off v mask))
  (let ((r (logand off #xFFC)))
    (declare (type u32 r))
    (pci-cfg-write *mch-cfg* r v mask)
    (when (or (= r #x90) (= r #x94))
      (dotimes (i 7) (pam-set i (cfg-byte *mch-cfg* (+ #x90 i)))))
    (when (= r #x9C) (map-changed)))
  nil)

(defun smramc () "SMRAMC (MCH 9Dh)" (cfg-byte *mch-cfg* #x9D))

(defun ecam-base ()
  "the ECAM window's base, or 0 while PCIEXBAR is disabled (its size other than 256 MiB is refused)"
  (let ((lo (pci-cfg-word *mch-cfg* (ash #x60 -2))))
    (declare (type u32 lo))
    (if (logbitp 0 lo) (logand lo #xF0000000) 0)))

;;; ---- the LPC bridge ------------------------------------------------------------------------------

(define-q35-pci lpc :dev 31 :fn 0)

(defun lpc-reset ()
  (let ((c *lpc-cfg*))
    (pci-cfg-init c #x8086 #x2918 2 #x060100 #x0007)
    (pci-cfg-subsystem c #x1AF4 #x1100)
    (pci-cfg-set c #xC #x00800000 #xFF)        ; header type 80h: device 31 has more functions
    (pci-cfg-set c #x40 1 #xFF80)              ; PMBASE
    (pci-cfg-set c #x44 0 #x87)                ; ACPI_CNTL
    (pci-cfg-set c #x60 #x80808080 #x8F8F8F8F) ; PIRQA-D_ROUT
    (pci-cfg-set c #x68 #x80808080 #x8F8F8F8F) ; PIRQE-H_ROUT
    (pci-cfg-set c #xF0 0 #xFFFFC001))         ; RCBA
  (dotimes (k 4096) (setf (aref *rcrb* k) 0))
  nil)

(defun lpc-cfg-read (off) (declare (type u32 off)) (pci-cfg-read *lpc-cfg* (logand off #xFFC)))
(defun lpc-line () 0)
(defun lpc-cfg-write (off v mask)
  (declare (type u32 off v mask))
  (pci-cfg-write *lpc-cfg* (logand off #xFFC) v mask)
  (pirq-update)
  nil)

(defun pm-base ()
  "the ACPI PM block's I/O base, or 0 while ACPI_CNTL does not decode it"
  (if (logbitp 7 (cfg-byte *lpc-cfg* #x44)) (logand (pci-cfg-word *lpc-cfg* (ash #x40 -2)) #xFF80) 0))

(defun sci-irq ()
  "the SCI's IRQ by ACPI_CNTL's bits 2:0 ([ICH9] *unverified*: 9, 10, 11, then 20-23 of the I/O APIC)"
  (case (logand (cfg-byte *lpc-cfg* #x44) 7) (1 10) (2 11) (4 20) (5 21) (6 22) (7 23) (otherwise 9)))

(defun pirq-route (i)
  "PIRQ I's (0-7: A-H) 8259 IRQ, or 16 when it is not routed"
  (declare (type u32 i))
  (let ((b (cfg-byte *lpc-cfg* (if (< i 4) (+ #x60 i) (+ #x64 i)))))
    (declare (type u32 b))
    (if (logbitp 7 b) 16 (logand b 15))))

(defun rcba ()
  (let ((w (pci-cfg-word *lpc-cfg* (ash #xF0 -2))))
    (declare (type u32 w))
    (if (logbitp 0 w) (logand w #xFFFFC000) 0)))

;;; ---- SMBus ---------------------------------------------------------------------------------------

(define-q35-pci smb :dev 31 :fn 3 :io t)

(defun smb-reset ()
  (let ((c *smb-cfg*))
    (pci-cfg-init c #x8086 #x2930 2 #x0C0500 #x0001)
    (pci-cfg-subsystem c #x1AF4 #x1100)
    (pci-cfg-bar c 4 +pci-bar-io+ 64)
    (pci-cfg-pin c 2)
    (pci-cfg-set c #x40 0 #x0F))
  (setq *smb-sts* 0)
  nil)

(defun smb-cfg-read (off) (declare (type u32 off)) (pci-cfg-read *smb-cfg* (logand off #xFFC)))
(defun smb-cfg-write (off v mask) (declare (type u32 off v mask)) (pci-cfg-write *smb-cfg* (logand off #xFFC) v mask) nil)
(defun smb-line () 0)

(defun smb-io-p (port)
  (declare (type u32 port))
  (let ((b (pci-cfg-bar-base *smb-cfg* 4)))
    (declare (type u32 b))
    (and (pci-cfg-io-p *smb-cfg*) (/= b 0) (>= port b) (< port (+ b 64)))))

;; the 32 ports of the SMBus host: HST_STS and HST_CNT (no device answers, so START ends at once with DEV_ERR)
(defdevice smbus :size 32 :width 8)
(defdevreg smbus hst-sts 0 :place *smb-sts* :fields ((device-error 2 1 :w1c)))
(defdevreg smbus hst-cnt 2 :access :wo :keep 0 :write ((when (logbitp 6 v) (setq *smb-sts* (logior *smb-sts* #x04)))))
(define-device-access smbus :read smbus-read :write smbus-write)

(defun smb-io-read (port size)
  (declare (type u32 port size) (ignorable size))
  (smbus-read port))

(defun smb-io-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (smbus-write port (logand v #xFF))
  nil)

;;; ---- the root complex register block (RCBA): kept words, read back ----------------------------------

(defun rcrb-read (off size)
  (declare (type u32 off size))
  (ldb (byte (* 8 size) (* 8 (logand off 3))) (aref *rcrb* (logand (ash off -2) 4095))))

(defun rcrb-write (off size v)
  (declare (type u32 off size v))
  (let ((k (logand (ash off -2) 4095)) (m (dev-lane-mask off size)))
    (declare (type u32 k m))
    (setf (aref *rcrb* k) (dev-merge (aref *rcrb* k) (wrap 32 (ash v (* 8 (logand off 3)))) m)))
  nil)
