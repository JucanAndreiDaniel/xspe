;;;; e1000.lisp - Intel 82540EM / 8254x Gigabit Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Intel PCI/PCI-X Family of Gigabit Ethernet Controllers Software Developer's
;;;; Manual (82540EP/EM, 82541xx, 82544GC/EI, 82545GM/EM, 82546GB/EB, 82547xx),
;;;; Rev. 4.0 ([INTEL-E1000]), Chapters 3 (Descriptors), 5 (EEPROM), 13 (Registers),
;;;; and M88E1011S PHY registers.
;;;;
;;;; BAR0 is a 128 KiB little-endian MMIO register window (aligned 32-bit registers).
;;;; Sub-word accesses are supported via E1000-READ-PART / E1000-WRITE-PART.
;;;;
;;;; - Interrupts (13.4.18-13.4.22): ICR auto-clears on read; ICS sets cause bits;
;;;;   IMS sets mask bits and reads the mask; IMC clears mask bits. DEV-IRQ bit 0
;;;;   is asserted whenever (ICR & IMS) != 0.
;;;; - EEPROM (5.3, 13.4.3-13.4.4): 64 x 16-bit Microwire 93C46 array accessible
;;;;   through EERD (immediate read) and EECD bit-banging (CS/SK/DI/DO).
;;;; - PHY (13.4.6): 32-register GMII PHY at PHYADD 1 via MDIC, reporting 1000 Mbps
;;;;   full-duplex link up and auto-negotiation complete.
;;;; - Transmit (3.3): Legacy TX descriptors (DEXT=0) and TCP/IP Context/Data
;;;;   descriptors (DEXT=1, DTYP=0/1) with IP/TCP/UDP one's-complement checksum
;;;;   offload, multi-descriptor frames up to EOP, short-frame padding (TCTL.PSP),
;;;;   and MAC loopback when RCTL.LBM = 1.
;;;; - Receive (3.2): Address filtering via RAL/RAH[0..15] (AV bit), BAM, UPE, MPE,
;;;;   and 4096-bit MTA multicast hash (RCTL.MO), configurable buffer sizes (BSIZE
;;;;   and BSEX), optional FCS append (unless RCTL.SECRC), and RXCSUM status bits.
;;;;
;;;; Not described yet: TCP segmentation offload (TSO), VLAN tag insertion/stripping
;;;; hardware modification, interrupt throttling timers (ITR/RDTR/TIDV fire
;;;; immediately), and jumbo frames beyond 16 KiB.

(in-package :dev.net.e1000)

(defconstant +e1000-max-pkt+ 16384)
(defconstant +e1000-desc-budget+ 1024)

;; Interrupt Cause bits ([INTEL-E1000] 13.4.18)
(defconstant +icr-txdw+   #x00000001)     ; Transmit Descriptor Written Back
(defconstant +icr-txqe+   #x00000002)     ; Transmit Queue Empty
(defconstant +icr-lsc+    #x00000004)     ; Link Status Change
(defconstant +icr-rxdmt0+ #x00000010)     ; Receive Descriptor Minimum Threshold
(defconstant +icr-rxo+    #x00000040)     ; Receiver Overrun
(defconstant +icr-rxt0+   #x00000080)     ; Receiver Timer Interrupt
(defconstant +icr-mdac+   #x00000200)     ; MDI/O Access Complete

;; TX descriptor command bits ([INTEL-E1000] 3.3.3)
(defconstant +txd-cmd-eop+  #x01)
(defconstant +txd-cmd-ifcs+ #x02)
(defconstant +txd-cmd-ic+   #x04)
(defconstant +txd-cmd-rs+   #x08)
(defconstant +txd-cmd-rps+  #x10)
(defconstant +txd-cmd-dext+ #x20)
(defconstant +txd-stat-dd+  #x01)

;; RX descriptor status bits ([INTEL-E1000] 3.2.3.1)
(defconstant +rxd-stat-dd+    #x01)
(defconstant +rxd-stat-eop+   #x02)
(defconstant +rxd-stat-ixsm+  #x04)
(defconstant +rxd-stat-tcpcs+ #x20)
(defconstant +rxd-stat-ipcs+  #x40)

;; Refusal bits
(defconstant +rf-tso+ 0)
(defconstant +rf-tx-big+ 1)

(defstruct (e1000 (:include dev))
  ;; Core registers
  (ctrl #x00000040 :type u32)             ; SLU set at reset
  (status #x00080083 :type u32)           ; FD | LU | SPEED=1000M | ASDV=1000M
  (eecd #x00000100 :type u32)             ; EE_PRES set
  (eerd 0 :type u32)
  (ctrl-ext 0 :type u32)
  (mdic #x10000000 :type u32)             ; Ready set
  (icr 0 :type u32)
  (itr 0 :type u32)
  (ims 0 :type u32)
  (rctl 0 :type u32)
  (tctl 0 :type u32)
  (tipg #x0060200A :type u32)
  (rxcsum 0 :type u32)
  ;; RX ring registers
  (rdbal 0 :type u32)
  (rdbah 0 :type u32)
  (rdlen 0 :type u32)
  (rdh 0 :type u32)
  (rdt 0 :type u32)
  (rdtr 0 :type u32)
  (radv 0 :type u32)
  ;; TX ring registers
  (tdbal 0 :type u32)
  (tdbah 0 :type u32)
  (tdlen 0 :type u32)
  (tdh 0 :type u32)
  (tdt 0 :type u32)
  (tidv 0 :type u32)
  (tadv 0 :type u32)
  ;; Filter tables
  (mta (make-array 128 :element-type 'u32 :initial-element 0) :type (simple-array u32 (128)))
  (ral (make-array 16 :element-type 'u32 :initial-element 0) :type (simple-array u32 (16)))
  (rah (make-array 16 :element-type 'u32 :initial-element 0) :type (simple-array u32 (16)))
  (vfta (make-array 128 :element-type 'u32 :initial-element 0) :type (simple-array u32 (128)))
  ;; Statistics counters
  (gprc 0 :type u32)
  (gptc 0 :type u32)
  (gorcl 0 :type u32)
  (gorch 0 :type u32)
  (gotcl 0 :type u32)
  (gotch 0 :type u32)
  (tpr 0 :type u32)
  (tpt 0 :type u32)
  (tx-frames 0 :type u64)
  (rx-frames 0 :type u64)
  ;; 64-word 93C46 EEPROM and bit-bang state
  (eeprom (make-array 64 :element-type 'u16 :initial-element 0) :type (simple-array u16 (64)))
  (ee-state 0 :type u32)                  ; 0=idle, 1=opcode/addr, 2=read-data
  (ee-bits 0 :type u32)
  (ee-shift 0 :type u32)
  (ee-out 0 :type u32)
  (ee-old-sk 0 :type u32)
  ;; 32-register GMII PHY (PHYADD 1)
  (phy (make-array 32 :element-type 'u16 :initial-element 0) :type (simple-array u16 (32)))
  ;; MAC address (default 52:54:00:12:34:56)
  (mac (make-array 6 :element-type 'u8 :initial-element 0) :type (simple-array u8 (6)))
  ;; TX assembly state & TCP/IP offload context ([INTEL-E1000] 3.3.5)
  (tx-buf (make-array 16384 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16384)))
  (tx-len 0 :type u32)
  (tx-ipcss 0 :type u32) (tx-ipcso 0 :type u32) (tx-ipcse 0 :type u32)
  (tx-tucss 0 :type u32) (tx-tucso 0 :type u32) (tx-tucse 0 :type u32)
  (tx-ctx-ip 0 :type u32) (tx-ctx-tcp 0 :type u32)
  (tx-sum-ip 0 :type u32) (tx-sum-tu 0 :type u32)
  (tx-leg-ic 0 :type u32) (tx-leg-css 0 :type u32) (tx-leg-cso 0 :type u32))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline e1000-dma-read8 e1000-dma-write8 e1000-tx-hook))

(defun e1000-dma-read8 (e pa)
  "Read 1 byte from guest physical memory at PA."
  (declare (type e1000 e) (type u64 pa) (ignore e))
  (dev-dma-read8 pa))

(defun e1000-dma-write8 (e pa v)
  "Write 1 byte V to guest physical memory at PA."
  (declare (type e1000 e) (type u64 pa) (type u32 v) (ignore e))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun e1000-tx-hook (e len)
  "Called when a complete Ethernet frame of LEN bytes is ready in (e1000-tx-buf e)."
  (declare (type e1000 e) (type u32 len) (ignore e len))
  nil)

(defun dma-rd16 (e pa)
  (declare (type e1000 e) (type u64 pa))
  (logior (e1000-dma-read8 e pa) (ash (e1000-dma-read8 e (+ pa 1)) 8)))

(defun dma-rd32 (e pa)
  (declare (type e1000 e) (type u64 pa))
  (logior (dma-rd16 e pa) (ash (dma-rd16 e (+ pa 2)) 16)))

(defun dma-rd64 (e pa)
  (declare (type e1000 e) (type u64 pa))
  (logior (dma-rd32 e pa) (ash (dma-rd32 e (+ pa 4)) 32)))

(defun dma-wr16 (e pa v)
  (declare (type e1000 e) (type u64 pa) (type u32 v))
  (e1000-dma-write8 e pa (logand v #xFF))
  (e1000-dma-write8 e (+ pa 1) (logand (ash v -8) #xFF))
  nil)

(defun dma-wr32 (e pa v)
  (declare (type e1000 e) (type u64 pa) (type u32 v))
  (dma-wr16 e pa v)
  (dma-wr16 e (+ pa 2) (ash v -16))
  nil)

;;; ---- Interrupts -----------------------------------------------------------------------------

(defun e1000-irq-update (e)
  (declare (type e1000 e))
  (setf (dev-irq e) (if (/= (logand (e1000-icr e) (e1000-ims e)) 0) 1 0))
  nil)

(defun e1000-raise-irq (e bits)
  (declare (type e1000 e) (type u32 bits))
  (setf (e1000-icr e) (logior (e1000-icr e) bits))
  (e1000-irq-update e))

(defun e1000-line (e)
  "Interrupt line level (1 when asserted, 0 otherwise)."
  (declare (type e1000 e))
  (dev-irq e))

;;; ---- 93C46 Serial EEPROM ([INTEL-E1000] 5.3, 13.4.3-13.4.4) ---------------------------------

(defun e1000-eeprom-init (e)
  "Populate 64-word EEPROM with MAC address, 82540EM PCI IDs, and 0xBABA checksum."
  (declare (type e1000 e))
  (let ((ee (e1000-eeprom e)) (m (e1000-mac e)) (sum 0))
    (declare (type (simple-array u16 (64)) ee) (type (simple-array u8 (6)) m) (type u32 sum))
    (dotimes (i 64) (setf (aref ee i) 0))
    ;; Words 0..2: Ethernet MAC address ([INTEL-E1000] Table 5-2)
    (setf (aref ee 0) (logior (aref m 0) (ash (aref m 1) 8))
          (aref ee 1) (logior (aref m 2) (ash (aref m 3) 8))
          (aref ee 2) (logior (aref m 4) (ash (aref m 5) 8))
          (aref ee #x0A) #x0408           ; Init Control Word 1
          (aref ee #x0B) #x100E           ; Subsystem ID (82540EM)
          (aref ee #x0C) #x8086           ; Subsystem Vendor ID (Intel)
          (aref ee #x0D) #x100E           ; Device ID (82540EM)
          (aref ee #x0E) #x8086           ; Vendor ID (Intel)
          (aref ee #x0F) #x3040)          ; Init Control Word 2
    ;; Word 0x3F: 16-bit checksum so sum of words 0x00..0x3F equals 0xBABA
    (dotimes (i 63) (setq sum (logand (+ sum (aref ee i)) #xFFFF)))
    (setf (aref ee 63) (logand (- #xBABA sum) #xFFFF)))
  nil)

(defun e1000-eecd-write (e v)
  "Bit-banged 93C46 Microwire serial EEPROM access ([INTEL-E1000] 13.4.3)."
  (declare (type e1000 e) (type u32 v))
  (let ((sk (logand v 1)) (cs (logand (ash v -1) 1)) (di (logand (ash v -2) 1)))
    (declare (type u32 sk cs di))
    (if (= cs 0)
        (setf (e1000-ee-state e) 0 (e1000-ee-bits e) 0 (e1000-ee-shift e) 0 (e1000-ee-out e) 0)
        (when (and (= (e1000-ee-old-sk e) 0) (= sk 1))
          (cond
            ((= (e1000-ee-state e) 0)
             (when (= di 1)               ; Start bit
               (setf (e1000-ee-state e) 1 (e1000-ee-bits e) 0 (e1000-ee-shift e) 0)))
            ((= (e1000-ee-state e) 1)
             (let ((sh (logior (ash (e1000-ee-shift e) 1) di))
                   (nb (+ (e1000-ee-bits e) 1)))
               (declare (type u32 sh nb))
               (setf (e1000-ee-shift e) sh (e1000-ee-bits e) nb)
               (when (= nb 8)             ; 2-bit opcode + 6-bit address
                 (if (= (ldb (byte 2 6) sh) 2) ; READ opcode 10b
                     (setf (e1000-ee-out e) (aref (e1000-eeprom e) (logand sh #x3F))
                           (e1000-ee-state e) 2 (e1000-ee-bits e) 16)
                     (setf (e1000-ee-state e) 0)))))
            ((= (e1000-ee-state e) 2)
             (if (> (e1000-ee-bits e) 0)
                 (setf (e1000-ee-bits e) (- (e1000-ee-bits e) 1)
                       (e1000-ee-out e) (logand (ash (e1000-ee-out e) 1) #x1FFFF))
                 (setf (e1000-ee-state e) 0 (e1000-ee-out e) 0))))))
    (setf (e1000-ee-old-sk e) sk)
    ;; Bit 16 holds the shifted-out MSB after each rising SK edge (dummy 0 before first data clock)
    (let ((do-bit (if (and (= (e1000-ee-state e) 2) (logbitp 16 (e1000-ee-out e))) 8 0))
          (gnt (if (logbitp 6 v) #x80 0)))
      (declare (type u32 do-bit gnt))
      (setf (e1000-eecd e) (logior (logand v #x00000077) #x00000100 do-bit gnt))))
  nil)

(defun e1000-eerd-write (e v)
  "Immediate EEPROM read via EERD ([INTEL-E1000] 13.4.4)."
  (declare (type e1000 e) (type u32 v))
  (let ((addr (ldb (byte 6 8) v)))
    (declare (type u32 addr))
    (if (logbitp 0 v)
        (setf (e1000-eerd e) (logior (ash (aref (e1000-eeprom e) addr) 16) (ash addr 8) #x10))
        (setf (e1000-eerd e) (logand v #x0000FF00))))
  nil)

;;; ---- GMII PHY & MDIC ([INTEL-E1000] 13.4.6) -------------------------------------------------

(defun e1000-phy-reset (e)
  "Reset internal M88E1011S Gigabit PHY registers to 1000 Mbps FD link up."
  (declare (type e1000 e))
  (let ((p (e1000-phy e)))
    (declare (type (simple-array u16 (32)) p))
    (dotimes (i 32) (setf (aref p i) 0))
    (setf (aref p 0) #x1140               ; BMCR: 1000M, AN enable, full duplex
          (aref p 1) #x796D               ; BMSR: 100/10, AN complete, link up, ext status
          (aref p 2) #x0141               ; PHYID1 (Marvell OUI)
          (aref p 3) #x0C20               ; PHYID2 (M88E1011S)
          (aref p 4) #x01E1               ; ANAR: 100/10 FD/HD
          (aref p 5) #x45E1               ; ANLPAR: partner 100/10 FD/HD + ACK
          (aref p 6) #x0007               ; ANER
          (aref p 9) #x0300               ; 1000BASE-T Control (FD/HD)
          (aref p 10) #x3800              ; 1000BASE-T Status (partner FD, local/remote RX OK)
          (aref p 15) #x3000              ; Extended Status (1000BASE-T FD/HD)
          (aref p 17) #xAC00))            ; PHY Specific Status: 1000M, FD, link up, resolved
  nil)

(defun e1000-mdic-write (e v)
  "Execute MDI read/write transaction on PHY 1 ([INTEL-E1000] 13.4.6)."
  (declare (type e1000 e) (type u32 v))
  (let ((reg (ldb (byte 5 16) v)) (phyadd (ldb (byte 5 21) v))
        (op (ldb (byte 2 26) v)) (data (logand v #xFFFF)) (err 0))
    (declare (type u32 reg phyadd op data err))
    (cond
      ((/= phyadd 1) (setq err #x40000000 data #xFFFF))
      ((= op 1)                           ; Write
       (when (and (= reg 0) (logbitp 15 data))
         (e1000-phy-reset e)
         (setq data (aref (e1000-phy e) 0)))
       (when (and (/= reg 1) (/= reg 2) (/= reg 3) (/= reg 10) (/= reg 15))
         (setf (aref (e1000-phy e) reg) (logand data #x7FFF))))
      ((= op 2)                           ; Read
       (setq data (aref (e1000-phy e) reg)))
      (t (setq err #x40000000)))
    (setf (e1000-mdic e) (logior (logand v #x2FFF0000) #x10000000 err (logand data #xFFFF)))
    (when (logbitp 29 v) (e1000-raise-irq e +icr-mdac+)))
  nil)

;;; ---- Checksum & Ethernet CRC helpers --------------------------------------------------------

(defun inet-csum-add (buf start end)
  "16-bit one's complement sum of BUF[START..END) in big-endian 16-bit words."
  (declare (type (simple-array u8 (16384)) buf) (type u32 start end))
  (let ((sum 0) (i start))
    (declare (type u32 sum i))
    (loop while (< (+ i 1) end) do
      (setq sum (+ sum (logior (ash (aref buf i) 8) (aref buf (+ i 1))))
            i (+ i 2)))
    (when (< i end)
      (setq sum (+ sum (ash (aref buf i) 8))))
    (loop while (> sum #xFFFF) do
      (setq sum (+ (logand sum #xFFFF) (ash sum -16))))
    (logand (lognot sum) #xFFFF)))

(defun e1000-put-csum (buf start end cso)
  (declare (type (simple-array u8 (16384)) buf) (type u32 start end cso))
  (when (and (< start end) (<= (+ cso 2) end))
    (let ((cs (inet-csum-add buf start end)))
      (declare (type u32 cs))
      (setf (aref buf cso) (logand (ash cs -8) #xFF)
            (aref buf (+ cso 1)) (logand cs #xFF))))
  nil)

(defun eth-crc32 (buf len)
  "Standard IEEE 802.3 Ethernet FCS (CRC-32, reflected polynomial 0xEDB88320)."
  (declare (type (simple-array u8 (16384)) buf) (type u32 len))
  (let ((crc #xFFFFFFFF))
    (declare (type u32 crc))
    (dotimes (i len)
      (setq crc (logxor crc (aref buf i)))
      (dotimes (b 8)
        (if (logbitp 0 crc)
            (setq crc (logxor (ash crc -1) #xEDB88320))
            (setq crc (ash crc -1)))))
    (wrap 32 (lognot crc))))

;;; ---- Receive path ([INTEL-E1000] 3.2, 13.4.23) ----------------------------------------------

(defun e1000-rx-buf-size (rctl)
  "Decode RX buffer size in bytes from RCTL.BSIZE (17:16) and RCTL.BSEX (25)."
  (declare (type u32 rctl))
  (let ((bs (ldb (byte 2 16) rctl)))
    (declare (type u32 bs))
    (if (logbitp 25 rctl)
        (case bs (1 16384) (2 8192) (3 4096) (t 2048))
        (case bs (0 2048) (1 1024) (2 512) (t 256)))))

(defun e1000-rx-accept-p (e buf len)
  "Address filter matching ([INTEL-E1000] 13.4.23, 13.4.37-39)."
  (declare (type e1000 e) (type (simple-array u8 (16384)) buf) (type u32 len))
  (when (< len 6) (return-from e1000-rx-accept-p nil))
  (let ((rctl (e1000-rctl e)) (b0 (aref buf 0)))
    (declare (type u32 rctl b0))
    ;; Broadcast: FF:FF:FF:FF:FF:FF
    (when (and (= b0 #xFF) (= (aref buf 1) #xFF) (= (aref buf 2) #xFF)
               (= (aref buf 3) #xFF) (= (aref buf 4) #xFF) (= (aref buf 5) #xFF))
      (return-from e1000-rx-accept-p (or (logbitp 15 rctl) (logbitp 4 rctl)))) ; BAM or MPE
    ;; Multicast: bit 0 of byte 0 is 1
    (when (logbitp 0 b0)
      (when (logbitp 4 rctl) (return-from e1000-rx-accept-p t)) ; MPE
      ;; MTA 12-bit hash extracted from bytes 4..5 according to RCTL.MO (13:12)
      (let* ((mo (ldb (byte 2 12) rctl))
             (raw (logior (aref buf 4) (ash (aref buf 5) 8)))
             (hash (logand (case mo (0 (ash raw -4)) (1 (ash raw -3)) (2 (ash raw -2)) (t raw)) #xFFF)))
        (declare (type u32 mo raw hash))
        (when (logbitp (logand hash 31) (aref (e1000-mta e) (ash hash -5)))
          (return-from e1000-rx-accept-p t))))
    ;; Unicast promiscuous
    (when (logbitp 3 rctl) (return-from e1000-rx-accept-p t)) ; UPE
    ;; Exact match against RAL/RAH[0..15]
    (let ((lo (logior b0 (ash (aref buf 1) 8) (ash (aref buf 2) 16) (ash (aref buf 3) 24)))
          (hi (logior (aref buf 4) (ash (aref buf 5) 8))))
      (declare (type u32 lo hi))
      (dotimes (i 16)
        (let ((rah (aref (e1000-rah e) i)))
          (declare (type u32 rah))
          (when (and (logbitp 31 rah)
                     (= (aref (e1000-ral e) i) lo)
                     (= (logand rah #xFFFF) hi))
            (return-from e1000-rx-accept-p t)))))
    nil))

(defun e1000-receive (e buf len)
  "Deliver an incoming Ethernet frame BUF[0..LEN) into the RX descriptor ring -> 1 accepted, 0 dropped."
  (declare (type e1000 e) (type (simple-array u8 (16384)) buf) (type u32 len))
  (let ((rctl (e1000-rctl e)) (rdlen (logand (e1000-rdlen e) #x000FFF80)))
    (declare (type u32 rctl rdlen))
    (when (or (not (logbitp 1 rctl)) (= rdlen 0) (= len 0) (> len (- +e1000-max-pkt+ 4)))
      (return-from e1000-receive 0))
    (unless (e1000-rx-accept-p e buf len)
      (return-from e1000-receive 0))
    ;; Append 4-byte FCS unless RCTL.SECRC (bit 26) is set
    (let* ((fcs-add (if (logbitp 26 rctl) 0 4))
           (total (+ len fcs-add))
           (fcs (if (= fcs-add 4) (eth-crc32 buf len) 0))
           (ndesc (ash rdlen -4))
           (bsize (e1000-rx-buf-size rctl))
           (base (logior (logand (e1000-rdbal e) #xFFFFFFF0) (ash (e1000-rdbah e) 32)))
           (rdh (e1000-rdh e))
           (rdt (e1000-rdt e))
           (sent 0))
      (declare (type u32 fcs-add total fcs ndesc bsize rdh rdt sent) (type u64 base))
      (when (= rdh rdt)
        (e1000-raise-irq e +icr-rxo+)
        (return-from e1000-receive 0))
      (loop while (< sent total) do
        (when (= rdh rdt)
          (setf (e1000-rdh e) rdh)
          (e1000-raise-irq e +icr-rxo+)
          (return-from e1000-receive 0))
        (let* ((dpa (+ base (* 16 rdh)))
               (bpa (dma-rd64 e dpa))
               (chunk (min bsize (- total sent)))
               (last-p (= (+ sent chunk) total))
               (st (logior +rxd-stat-dd+ (if last-p +rxd-stat-eop+ 0))))
          (declare (type u64 dpa bpa) (type u32 chunk st))
          (dotimes (i chunk)
            (let* ((pos (+ sent i))
                   (byte (if (< pos len)
                             (aref buf pos)
                             (logand (ash fcs (- (* 8 (- pos len)))) #xFF))))
              (declare (type u32 pos byte))
              (e1000-dma-write8 e (+ bpa i) byte)))
          (when (and last-p (logbitp 8 (e1000-rxcsum e))) (setq st (logior st +rxd-stat-ipcs+)))
          (when (and last-p (logbitp 9 (e1000-rxcsum e))) (setq st (logior st +rxd-stat-tcpcs+)))
          (dma-wr16 e (+ dpa 8) chunk)    ; Length
          (dma-wr16 e (+ dpa 10) 0)       ; Checksum
          (e1000-dma-write8 e (+ dpa 12) st) ; Status
          (e1000-dma-write8 e (+ dpa 13) 0)  ; Errors
          (dma-wr16 e (+ dpa 14) 0)       ; Special
          (setq sent (+ sent chunk) rdh (+ rdh 1))
          (when (>= rdh ndesc) (setq rdh 0))))
      (setf (e1000-rdh e) rdh
            (e1000-gprc e) (wrap 32 (+ (e1000-gprc e) 1))
            (e1000-tpr e) (wrap 32 (+ (e1000-tpr e) 1))
            (e1000-rx-frames e) (+ (e1000-rx-frames e) 1))
      (let ((new-gorcl (wrap 32 (+ (e1000-gorcl e) total))))
        (declare (type u32 new-gorcl))
        (when (< new-gorcl (e1000-gorcl e)) (setf (e1000-gorch e) (wrap 32 (+ (e1000-gorch e) 1))))
        (setf (e1000-gorcl e) new-gorcl))
      ;; Check RDMTS threshold
      (let* ((avail (if (>= rdt rdh) (- rdt rdh) (+ (- ndesc rdh) rdt)))
             (rdmts (ldb (byte 2 8) rctl))
             (thresh (ash ndesc (- (+ rdmts 1)))))
        (declare (type u32 avail rdmts thresh))
        (e1000-raise-irq e (logior +icr-rxt0+ (if (<= avail thresh) +icr-rxdmt0+ 0))))
      1)))

;;; ---- Transmit path ([INTEL-E1000] 3.3, 13.4.33) ---------------------------------------------

(defun e1000-finish-tx (e)
  "Complete assembled TX frame: pad, apply checksum offloads, emit to hook/loopback."
  (declare (type e1000 e))
  (let ((len (e1000-tx-len e)) (buf (e1000-tx-buf e)))
    (declare (type u32 len) (type (simple-array u8 (16384)) buf))
    (when (> len 0)
      ;; Pad short packets to 60 bytes when TCTL.PSP (bit 3) is set
      (when (and (logbitp 3 (e1000-tctl e)) (< len 60))
        (loop while (< len 60) do
          (setf (aref buf len) 0)
          (setq len (+ len 1))))
      ;; Apply legacy or TCP/IP context checksum offloads
      (when (= (e1000-tx-leg-ic e) 1)
        (e1000-put-csum buf (e1000-tx-leg-css e) len (e1000-tx-leg-cso e)))
      (when (= (e1000-tx-sum-ip e) 1)
        (let ((end (if (= (e1000-tx-ipcse e) 0) len (+ (e1000-tx-ipcse e) 1))))
          (declare (type u32 end))
          (e1000-put-csum buf (e1000-tx-ipcss e) (min end len) (e1000-tx-ipcso e))))
      (when (= (e1000-tx-sum-tu e) 1)
        (let ((end (if (= (e1000-tx-tucse e) 0) len (+ (e1000-tx-tucse e) 1))))
          (declare (type u32 end))
          (e1000-put-csum buf (e1000-tx-tucss e) (min end len) (e1000-tx-tucso e))))
      ;; Update counters
      (setf (e1000-gptc e) (wrap 32 (+ (e1000-gptc e) 1))
            (e1000-tpt e) (wrap 32 (+ (e1000-tpt e) 1))
            (e1000-tx-frames e) (+ (e1000-tx-frames e) 1))
      (let ((new-gotcl (wrap 32 (+ (e1000-gotcl e) len))))
        (declare (type u32 new-gotcl))
        (when (< new-gotcl (e1000-gotcl e)) (setf (e1000-gotch e) (wrap 32 (+ (e1000-gotch e) 1))))
        (setf (e1000-gotcl e) new-gotcl))
      (e1000-tx-hook e len)
      ;; Internal MAC loopback when RCTL.LBM (7:6) = 1
      (when (= (ldb (byte 2 6) (e1000-rctl e)) 1)
        (e1000-receive e buf len))))
  (setf (e1000-tx-len e) 0 (e1000-tx-sum-ip e) 0 (e1000-tx-sum-tu e) 0 (e1000-tx-leg-ic e) 0)
  nil)

(defun e1000-poll-tx (e)
  "Process pending descriptors in the TX ring from TDH to TDT."
  (declare (type e1000 e))
  (let ((tctl (e1000-tctl e)) (tdlen (logand (e1000-tdlen e) #x000FFF80)))
    (declare (type u32 tctl tdlen))
    (when (or (not (logbitp 1 tctl)) (= tdlen 0)) (return-from e1000-poll-tx nil))
    (let* ((ndesc (ash tdlen -4))
           (base (logior (logand (e1000-tdbal e) #xFFFFFFF0) (ash (e1000-tdbah e) 32)))
           (tdh (e1000-tdh e))
           (tdt (e1000-tdt e))
           (cause 0)
           (steps 0))
      (declare (type u32 ndesc tdh tdt cause steps) (type u64 base))
      (loop while (and (/= tdh tdt) (< steps +e1000-desc-budget+)) do
        (let* ((dpa (+ base (* 16 tdh)))
               (lo (dma-rd32 e dpa))
               (hi (dma-rd32 e (+ dpa 4)))
               (w2 (dma-rd32 e (+ dpa 8)))
               (w3 (dma-rd32 e (+ dpa 12)))
               (cmd (ldb (byte 8 24) w2))
               (dext (logbitp 5 cmd)))
          (declare (type u64 dpa) (type u32 lo hi w2 w3 cmd))
          (cond
            ((not dext)                   ; Legacy TX Descriptor ([INTEL-E1000] 3.3.3)
             (let ((bpa (logior lo (ash hi 32))) (seg (logand w2 #xFFFF)))
               (declare (type u64 bpa) (type u32 seg))
               (when (logbitp 2 cmd)      ; IC: Insert Checksum
                 (setf (e1000-tx-leg-ic e) 1
                       (e1000-tx-leg-cso e) (ldb (byte 8 16) w2)
                       (e1000-tx-leg-css e) (ldb (byte 8 8) w3)))
               (dotimes (i seg)
                 (if (< (e1000-tx-len e) +e1000-max-pkt+)
                     (progn (setf (aref (e1000-tx-buf e) (e1000-tx-len e)) (e1000-dma-read8 e (+ bpa i))
                                  (e1000-tx-len e) (+ (e1000-tx-len e) 1)))
                     (dev-refuse e +rf-tx-big+ "e1000: TX frame exceeds 16384 bytes: truncated")))
               (when (logbitp 0 cmd) (e1000-finish-tx e))
               (when (/= (logand cmd (logior +txd-cmd-rs+ +txd-cmd-rps+)) 0)
                 (e1000-dma-write8 e (+ dpa 12) (logior (logand w3 #xFF) +txd-stat-dd+))
                 (setq cause (logior cause +icr-txdw+)))))
            ((= (ldb (byte 4 20) w2) 0)   ; TCP/IP Context Descriptor (DTYP=0, [INTEL-E1000] 3.3.5.1)
             (setf (e1000-tx-ipcss e) (logand lo #xFF)
                   (e1000-tx-ipcso e) (ldb (byte 8 8) lo)
                   (e1000-tx-ipcse e) (ldb (byte 16 16) lo)
                   (e1000-tx-tucss e) (logand hi #xFF)
                   (e1000-tx-tucso e) (ldb (byte 8 8) hi)
                   (e1000-tx-tucse e) (ldb (byte 16 16) hi)
                   (e1000-tx-ctx-ip e) (if (logbitp 25 w2) 1 0)
                   (e1000-tx-ctx-tcp e) (if (logbitp 24 w2) 1 0))
             (when (logbitp 3 cmd)        ; RS
               (e1000-dma-write8 e (+ dpa 12) (logior (logand w3 #xFF) +txd-stat-dd+))
               (setq cause (logior cause +icr-txdw+))))
            ((= (ldb (byte 4 20) w2) 1)   ; TCP/IP Data Descriptor (DTYP=1, [INTEL-E1000] 3.3.5.2)
             (let ((bpa (logior lo (ash hi 32))) (seg (logand w2 #xFFFFF))
                   (popts (ldb (byte 8 8) w3)))
               (declare (type u64 bpa) (type u32 seg popts))
               ;; DCMD bits ([INTEL-E1000] Table 3-13): bit 2 = TSE, bit 6 = VLE
               (when (logbitp 2 cmd)      ; TSE (TCP Segmentation Enable)
                 (dev-refuse e +rf-tso+ "e1000: TSO (DCMD.TSE) is not described: sent as single frame"))
               (when (logbitp 0 popts) (setf (e1000-tx-sum-ip e) 1))
               (when (logbitp 1 popts) (setf (e1000-tx-sum-tu e) 1))
               (dotimes (i seg)
                 (if (< (e1000-tx-len e) +e1000-max-pkt+)
                     (progn (setf (aref (e1000-tx-buf e) (e1000-tx-len e)) (e1000-dma-read8 e (+ bpa i))
                                  (e1000-tx-len e) (+ (e1000-tx-len e) 1)))
                     (dev-refuse e +rf-tx-big+ "e1000: TX frame exceeds 16384 bytes: truncated")))
               (when (logbitp 0 cmd) (e1000-finish-tx e))
               (when (logbitp 3 cmd)
                 (e1000-dma-write8 e (+ dpa 12) (logior (logand w3 #xFF) +txd-stat-dd+))
                 (setq cause (logior cause +icr-txdw+)))))
            (t nil)))
        (setq tdh (+ tdh 1) steps (+ steps 1))
        (when (>= tdh ndesc) (setq tdh 0)))
      (setf (e1000-tdh e) tdh)
      (when (and (= tdh tdt) (> steps 0)) (setq cause (logior cause +icr-txqe+)))
      (when (/= cause 0) (e1000-raise-irq e cause))))
  nil)

;;; ---- Reset & MAC configuration --------------------------------------------------------------

(defun e1000-soft-reset (e)
  "Device reset (CTRL.RST, [INTEL-E1000] 13.4.1)."
  (declare (type e1000 e))
  (setf (e1000-ctrl e) #x00000040
        (e1000-status e) #x00080083
        (e1000-eecd e) #x00000100
        (e1000-eerd e) 0
        (e1000-ctrl-ext e) 0
        (e1000-mdic e) #x10000000
        (e1000-icr e) 0 (e1000-itr e) 0 (e1000-ims e) 0
        (e1000-rctl e) 0 (e1000-tctl e) 0 (e1000-tipg e) #x0060200A (e1000-rxcsum e) 0
        (e1000-rdbal e) 0 (e1000-rdbah e) 0 (e1000-rdlen e) 0 (e1000-rdh e) 0 (e1000-rdt e) 0
        (e1000-rdtr e) 0 (e1000-radv e) 0
        (e1000-tdbal e) 0 (e1000-tdbah e) 0 (e1000-tdlen e) 0 (e1000-tdh e) 0 (e1000-tdt e) 0
        (e1000-tidv e) 0 (e1000-tadv e) 0
        (e1000-tx-len e) 0 (e1000-tx-sum-ip e) 0 (e1000-tx-sum-tu e) 0 (e1000-tx-leg-ic e) 0
        (e1000-ee-state e) 0 (e1000-ee-bits e) 0 (e1000-ee-shift e) 0 (e1000-ee-out e) 0 (e1000-ee-old-sk e) 0)
  ;; Reload RAL0/RAH0 from EEPROM MAC ([INTEL-E1000] 13.4.38-39)
  (let ((m (e1000-mac e)))
    (declare (type (simple-array u8 (6)) m))
    (setf (aref (e1000-ral e) 0) (logior (aref m 0) (ash (aref m 1) 8) (ash (aref m 2) 16) (ash (aref m 3) 24))
          (aref (e1000-rah e) 0) (logior #x80000000 (aref m 4) (ash (aref m 5) 8))))
  (e1000-phy-reset e)
  (e1000-irq-update e)
  nil)

(defun e1000-set-mac (e b0 b1 b2 b3 b4 b5)
  "Configure 6-byte Ethernet MAC address and update EEPROM and RAL0/RAH0."
  (declare (type e1000 e) (type u32 b0 b1 b2 b3 b4 b5))
  (let ((m (e1000-mac e)))
    (declare (type (simple-array u8 (6)) m))
    (setf (aref m 0) (logand b0 #xFF) (aref m 1) (logand b1 #xFF)
          (aref m 2) (logand b2 #xFF) (aref m 3) (logand b3 #xFF)
          (aref m 4) (logand b4 #xFF) (aref m 5) (logand b5 #xFF)))
  (e1000-eeprom-init e)
  (setf (aref (e1000-ral e) 0) (logior (logand b0 #xFF) (ash (logand b1 #xFF) 8)
                                       (ash (logand b2 #xFF) 16) (ash (logand b3 #xFF) 24))
        (aref (e1000-rah e) 0) (logior #x80000000 (logand b4 #xFF) (ash (logand b5 #xFF) 8)))
  nil)

;;; ---- Declarative MMIO Register Map ([INTEL-E1000] Table 13-2) -------------------------------

(defdevice e1000 :size #x20000 :width 32 :order :le :lanes t :state (e1000 e :declared t)
  :rest (dev-read e off)
  :rest-write ((dev-store e off v mask)))

(defdevreg e1000 ctrl #x00000 :place (e1000-ctrl e) :reset #x00000040
  :write ((when (logbitp 31 written) (e1000-phy-reset e))
          (when (logbitp 26 written) (e1000-soft-reset e))))
(defdevreg e1000 status #x00008 :place (e1000-status e) :access :ro :reset #x00080083)
(defdevreg e1000 eecd #x00010 :place (e1000-eecd e) :access :ro :reset #x00000100
  :write ((e1000-eecd-write e v)))
(defdevreg e1000 eerd #x00014 :place (e1000-eerd e) :access :ro :reset 0
  :write ((e1000-eerd-write e v)))
(defdevreg e1000 ctrl-ext #x00018 :place (e1000-ctrl-ext e) :reset 0)
(defdevreg e1000 mdic #x00020 :place (e1000-mdic e) :access :ro :reset #x10000000
  :write ((e1000-mdic-write e v)))

(defdevreg e1000 icr #x000C0 :place (e1000-icr e) :access :ro :read-acts t
  :read (let ((val (e1000-icr e)))
          (declare (type u32 val))
          (setf (e1000-icr e) 0)
          (e1000-irq-update e)
          val)
  :write ((setf (e1000-icr e) (logand (e1000-icr e) (wrap 32 (lognot written))))
          (e1000-irq-update e)))
(defdevreg e1000 itr #x000C4 :place (e1000-itr e) :keep #xFFFF)
(defdevreg e1000 ics #x000C8 :access :wo
  :write ((e1000-raise-irq e written)))
(defdevreg e1000 ims #x000D0 :place (e1000-ims e) :fields ((mask 0 32 :w1s))
  :write ((e1000-irq-update e)))
(defdevreg e1000 imc #x000D8 :access :wo
  :write ((setf (e1000-ims e) (logand (e1000-ims e) (wrap 32 (lognot written))))
          (e1000-irq-update e)))

(defdevreg e1000 rctl #x00100 :place (e1000-rctl e))
(defdevreg e1000 tctl #x00400 :place (e1000-tctl e))
(defdevreg e1000 tipg #x00410 :place (e1000-tipg e) :reset #x0060200A)

(defdevreg e1000 rdbal #x02800 :place (e1000-rdbal e) :keep #xFFFFFFF0)
(defdevreg e1000 rdbah #x02804 :place (e1000-rdbah e))
(defdevreg e1000 rdlen #x02808 :place (e1000-rdlen e) :keep #x000FFF80)
(defdevreg e1000 rdh   #x02810 :place (e1000-rdh e) :keep #xFFFF)
(defdevreg e1000 rdt   #x02818 :place (e1000-rdt e) :keep #xFFFF)
(defdevreg e1000 rdtr  #x02820 :place (e1000-rdtr e) :keep #xFFFF)
(defdevreg e1000 radv  #x0282C :place (e1000-radv e) :keep #xFFFF)

(defdevreg e1000 tdbal #x03800 :place (e1000-tdbal e) :keep #xFFFFFFF0)
(defdevreg e1000 tdbah #x03804 :place (e1000-tdbah e))
(defdevreg e1000 tdlen #x03808 :place (e1000-tdlen e) :keep #x000FFF80)
(defdevreg e1000 tdh   #x03810 :place (e1000-tdh e) :keep #xFFFF)
(defdevreg e1000 tdt   #x03818 :place (e1000-tdt e) :keep #xFFFF :write ((e1000-poll-tx e)))
(defdevreg e1000 tidv  #x03820 :place (e1000-tidv e) :keep #xFFFF)
(defdevreg e1000 tadv  #x0382C :place (e1000-tadv e) :keep #xFFFF)

;; Statistics counters (read-to-clear per [INTEL-E1000] 13.4.36)
(defdevreg e1000 gprc  #x04074 :place (e1000-gprc e) :access :ro :read-acts t
  :read (let ((v (e1000-gprc e))) (declare (type u32 v)) (setf (e1000-gprc e) 0) v))
(defdevreg e1000 gptc  #x04080 :place (e1000-gptc e) :access :ro :read-acts t
  :read (let ((v (e1000-gptc e))) (declare (type u32 v)) (setf (e1000-gptc e) 0) v))
(defdevreg e1000 gorcl #x04088 :place (e1000-gorcl e) :access :ro :read-acts t
  :read (let ((v (e1000-gorcl e))) (declare (type u32 v)) (setf (e1000-gorcl e) 0) v))
(defdevreg e1000 gorch #x0408C :place (e1000-gorch e) :access :ro :read-acts t
  :read (let ((v (e1000-gorch e))) (declare (type u32 v)) (setf (e1000-gorch e) 0) v))
(defdevreg e1000 gotcl #x04090 :place (e1000-gotcl e) :access :ro :read-acts t
  :read (let ((v (e1000-gotcl e))) (declare (type u32 v)) (setf (e1000-gotcl e) 0) v))
(defdevreg e1000 gotch #x04094 :place (e1000-gotch e) :access :ro :read-acts t
  :read (let ((v (e1000-gotch e))) (declare (type u32 v)) (setf (e1000-gotch e) 0) v))
(defdevreg e1000 tpr   #x040D0 :place (e1000-tpr e) :access :ro :read-acts t
  :read (let ((v (e1000-tpr e))) (declare (type u32 v)) (setf (e1000-tpr e) 0) v))
(defdevreg e1000 tpt   #x040D4 :place (e1000-tpt e) :access :ro :read-acts t
  :read (let ((v (e1000-tpt e))) (declare (type u32 v)) (setf (e1000-tpt e) 0) v))

(defdevreg e1000 rxcsum #x05000 :place (e1000-rxcsum e) :keep #x03FF)
(defdevreg e1000 mta (#x05200 :count 128 :stride 4) :place (aref (e1000-mta e) i))
(defdevreg e1000 ral (#x05400 :count 16 :stride 8) :place (aref (e1000-ral e) i))
(defdevreg e1000 rah (#x05404 :count 16 :stride 8) :place (aref (e1000-rah e) i) :keep #x8003FFFF)
(defdevreg e1000 vfta (#x05600 :count 128 :stride 4) :place (aref (e1000-vfta e) i))

(define-device-access e1000 :read e1000-read :write e1000-write :parts (e1000-read-part e1000-write-part))

(defun e1000-reset (e)
  "Full power-on reset of the 82540EM controller."
  (declare (type e1000 e))
  (dev-reset e)
  (dotimes (i 128) (setf (aref (e1000-mta e) i) 0 (aref (e1000-vfta e) i) 0))
  (dotimes (i 16) (setf (aref (e1000-ral e) i) 0 (aref (e1000-rah e) i) 0))
  (setf (e1000-gprc e) 0 (e1000-gptc e) 0 (e1000-gorcl e) 0 (e1000-gorch e) 0
        (e1000-gotcl e) 0 (e1000-gotch e) 0 (e1000-tpr e) 0 (e1000-tpt e) 0
        (e1000-tx-frames e) 0 (e1000-rx-frames e) 0)
  (when (and (= (aref (e1000-mac e) 0) 0) (= (aref (e1000-mac e) 1) 0)
             (= (aref (e1000-mac e) 2) 0) (= (aref (e1000-mac e) 3) 0)
             (= (aref (e1000-mac e) 4) 0) (= (aref (e1000-mac e) 5) 0))
    (e1000-set-mac e #x52 #x54 #x00 #x12 #x34 #x56))
  (e1000-eeprom-init e)
  (e1000-soft-reset e))
