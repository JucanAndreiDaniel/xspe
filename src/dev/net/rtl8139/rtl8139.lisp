;;;; rtl8139.lisp - Realtek RTL8139 Fast Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Realtek RTL8139(A/B) Single-Chip-Multifunction 100/10Mbps Ethernet
;;;; Controller Datasheet, Rev. 1.4 ([RTL8139]), Section 5 (Register Descriptions)
;;;; and Section 6 (Functional Description).
;;;;
;;;; 256-byte little-endian register space (I/O BAR0 / MMIO BAR1), accessed as
;;;; 32-bit words with byte lanes (RTL8139-READ/WRITE) or 8/16/32-bit sub-word
;;;; accesses (RTL8139-READ-PART/WRITE-PART).
;;;;
;;;; - IDR0..5 (00h..05h): 6-byte MAC address; writable only when 9346CR.EEM=11b.
;;;; - MAR0..7 (08h..0Fh): 64-bit multicast hash filter (top 6 bits of IEEE CRC-32).
;;;; - TSD0..3 (10h..1Ch) and TSAD0..3 (20h..2Ch): 4 transmit descriptors; writing
;;;;   TSD[i] with OWN=0 while CR.TE=1 transmits the frame at TSAD[i], pads to 60
;;;;   bytes, sets OWN|TOK, and raises ISR.TOK.
;;;; - RX Ring: RBSTART (30h), CR (37h: BUFE/TE/RE/RST), CAPR (38h, reset FFF0h),
;;;;   CBR (3Ah), RCR (44h: AAP/APM/AM/AB/WRAP/RBLEN). Prepends 4-byte header
;;;;   (status + length incl. 4-byte FCS), aligns CBR to 4 bytes, raises ISR.ROK.
;;;; - 9346CR (50h): 64-word 93C46 Microwire serial EEPROM.
;;;; - Internal MII PHY (62h..6Ah): BMCR, BMSR (100M FD link up), ANAR, ANLPAR, ANER.
;;;;
;;;; Not described yet: C+ descriptor ring mode (RTL8139C+ extended mode),
;;;; Wake-on-LAN, and timer-based TCTR/TIMERINT interrupts.

(in-package :dev.net.rtl8139)

(defconstant +rtl-max-pkt+ 4096)

;; Interrupt bits in IMR (3Ch) and ISR (3Eh) ([RTL8139] 5.10-5.11)
(defconstant +isr-rok+   #x0001)
(defconstant +isr-rer+   #x0002)
(defconstant +isr-tok+   #x0004)
(defconstant +isr-ter+   #x0008)
(defconstant +isr-rxovw+ #x0010)
(defconstant +isr-pun+   #x0020)
(defconstant +isr-fovw+  #x0040)

;; RX packet header status bits ([RTL8139] 6.3)
(defconstant +rx-rok+ #x0001)
(defconstant +rx-mar+ #x2000)
(defconstant +rx-pam+ #x4000)
(defconstant +rx-bar+ #x8000)

(defstruct (rtl8139 (:include dev))
  ;; Register backing slots
  (idr03 0 :type u32)
  (idr45 0 :type u32)
  (mar03 0 :type u32)
  (mar47 0 :type u32)
  (tsd (make-array 4 :element-type 'u32 :initial-element #x2000) :type (simple-array u32 (4)))
  (tsad (make-array 4 :element-type 'u32 :initial-element 0) :type (simple-array u32 (4)))
  (rbstart 0 :type u32)
  (erbcr-cr #x01000000 :type u32)         ; CR.BUFE=1 at byte 3 (37h)
  (capr-cbr #x0000FFF0 :type u32)         ; CAPR=FFF0h, CBR=0000h
  (imr-isr 0 :type u32)                   ; low16=IMR, high16=ISR
  (tcr #x74000000 :type u32)              ; HWVERID RTL8139B/C *(unverified)*
  (rcr 0 :type u32)
  (tctr 0 :type u32)
  (mpc 0 :type u32)
  (cfg9346 #x00000000 :type u32)          ; byte0=9346CR, byte1=CFG0, byte2=CFG1
  (timerint 0 :type u32)
  (msr-cfg #x00000000 :type u32)          ; byte0=MSR (LINKB=0 link up, SPEED10=0 100M)
  (mulint-rerid #x00100000 :type u32)
  (bmcr #x3100 :type u32)                 ; 100M, AN enable, Full Duplex
  (bmsr #x782D :type u32)                 ; 100/10 FD/HD, AN complete, Link Up
  (anar #x05E1 :type u32)
  (anlpar #x05E1 :type u32)
  (aner #x0001 :type u32)
  ;; 64-word 93C46 EEPROM and bit-bang state
  (eeprom (make-array 64 :element-type 'u16 :initial-element 0) :type (simple-array u16 (64)))
  (ee-state 0 :type u32)
  (ee-bits 0 :type u32)
  (ee-shift 0 :type u32)
  (ee-out 0 :type u32)
  (ee-old-sk 0 :type u32)
  ;; MAC and TX staging
  (mac (make-array 6 :element-type 'u8 :initial-element 0) :type (simple-array u8 (6)))
  (tx-buf (make-array 4096 :element-type 'u8 :initial-element 0) :type (simple-array u8 (4096)))
  (tx-frames 0 :type u64)
  (rx-frames 0 :type u64))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline rtl8139-dma-read8 rtl8139-dma-write8 rtl8139-tx-hook))

(defun rtl8139-dma-read8 (r pa)
  (declare (type rtl8139 r) (type u64 pa) (ignore r))
  (dev-dma-read8 pa))

(defun rtl8139-dma-write8 (r pa v)
  (declare (type rtl8139 r) (type u64 pa) (type u32 v) (ignore r))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun rtl8139-tx-hook (r len)
  "Called when a TX frame of LEN bytes is ready in (rtl8139-tx-buf r)."
  (declare (type rtl8139 r) (type u32 len) (ignore r len))
  nil)

;;; ---- Interrupts & helpers -------------------------------------------------------------------

(defun rtl-irq-update (r)
  (declare (type rtl8139 r))
  (let ((imr (logand (rtl8139-imr-isr r) #xFFFF))
        (isr (ldb (byte 16 16) (rtl8139-imr-isr r))))
    (declare (type u32 imr isr))
    (setf (dev-irq r) (if (/= (logand imr isr) 0) 1 0)))
  nil)

(defun rtl-raise-irq (r bits)
  (declare (type rtl8139 r) (type u32 bits))
  (setf (rtl8139-imr-isr r) (logior (rtl8139-imr-isr r) (ash (logand bits #xFFFF) 16)))
  (rtl-irq-update r))

(defun rtl8139-line (r)
  (declare (type rtl8139 r))
  (dev-irq r))

(defun rtl-ring-size (rcr)
  (declare (type u32 rcr))
  (case (ldb (byte 2 11) rcr) (0 8192) (1 16384) (2 32768) (t 65536)))

(defun rtl-update-bufe (r)
  "CR.BUFE (bit 0 of CR / bit 24 of erbcr-cr) is 1 iff (CAPR + 16) mod ring-size == CBR mod ring-size."
  (declare (type rtl8139 r))
  (let* ((rsize (rtl-ring-size (rtl8139-rcr r)))
         (capr (logand (rtl8139-capr-cbr r) #xFFFF))
         (cbr (ldb (byte 16 16) (rtl8139-capr-cbr r)))
         (empty (= (mod (logand (+ capr 16) #xFFFF) rsize) (mod cbr rsize))))
    (declare (type u32 rsize capr cbr))
    (setf (rtl8139-erbcr-cr r)
          (if empty
              (logior (rtl8139-erbcr-cr r) #x01000000)
              (logand (rtl8139-erbcr-cr r) #xFEFFFFFF))))
  nil)

(defun rtl-crc32 (buf len)
  "IEEE 802.3 Ethernet CRC-32 (reflected polynomial 0xEDB88320)."
  (declare (type (simple-array u8 (4096)) buf) (type u32 len))
  (let ((crc #xFFFFFFFF))
    (declare (type u32 crc))
    (dotimes (i len)
      (setq crc (logxor crc (aref buf i)))
      (dotimes (b 8)
        (if (logbitp 0 crc)
            (setq crc (logxor (ash crc -1) #xEDB88320))
            (setq crc (ash crc -1)))))
    (wrap 32 (lognot crc))))

(defun rtl-mcast-hash (buf)
  "RTL8139 6-bit multicast hash: top 6 bits of big-endian CRC-32 over 6-byte destination MAC."
  (declare (type (simple-array u8 (4096)) buf))
  (let ((crc #xFFFFFFFF))
    (declare (type u32 crc))
    (dotimes (i 6)
      (let ((byte (aref buf i)))
        (declare (type u32 byte))
        (dotimes (b 8)
          (let ((bit (logxor (logand (ash crc -31) 1) (logand (ash byte (- b)) 1))))
            (declare (type u32 bit))
            (setq crc (wrap 32 (ash crc 1)))
            (when (= bit 1) (setq crc (logxor crc #x04C11DB7)))))))
    (ldb (byte 6 26) crc)))

;;; ---- 93C46 Serial EEPROM ([RTL8139] 5.14) ---------------------------------------------------

(defun rtl-eeprom-init (r)
  (declare (type rtl8139 r))
  (let ((ee (rtl8139-eeprom r)) (m (rtl8139-mac r)))
    (declare (type (simple-array u16 (64)) ee) (type (simple-array u8 (6)) m))
    (dotimes (i 64) (setf (aref ee i) 0))
    (setf (aref ee 0) #x8129              ; RTL8139 EEPROM signature
          (aref ee 1) #x10EC              ; Realtek PCI Vendor ID
          (aref ee 2) #x8139              ; RTL8139 PCI Device ID
          (aref ee 7) (logior (aref m 0) (ash (aref m 1) 8))
          (aref ee 8) (logior (aref m 2) (ash (aref m 3) 8))
          (aref ee 9) (logior (aref m 4) (ash (aref m 5) 8))))
  nil)

(defun rtl-9346-write (r byte)
  "Bit-banged 93C46 Microwire serial EEPROM when EEM=10b ([RTL8139] 5.14)."
  (declare (type rtl8139 r) (type u32 byte))
  (let ((eem (ldb (byte 2 6) byte))
        (cs (ldb (byte 1 3) byte))
        (sk (ldb (byte 1 2) byte))
        (di (ldb (byte 1 1) byte)))
    (declare (type u32 eem cs sk di))
    (if (or (/= eem 2) (= cs 0))
        (setf (rtl8139-ee-state r) 0 (rtl8139-ee-bits r) 0 (rtl8139-ee-shift r) 0 (rtl8139-ee-out r) 0)
        (when (and (= (rtl8139-ee-old-sk r) 0) (= sk 1))
          (cond
            ((= (rtl8139-ee-state r) 0)
             (when (= di 1)
               (setf (rtl8139-ee-state r) 1 (rtl8139-ee-bits r) 0 (rtl8139-ee-shift r) 0)))
            ((= (rtl8139-ee-state r) 1)
             (let ((sh (logior (ash (rtl8139-ee-shift r) 1) di))
                   (nb (+ (rtl8139-ee-bits r) 1)))
               (declare (type u32 sh nb))
               (setf (rtl8139-ee-shift r) sh (rtl8139-ee-bits r) nb)
               (when (= nb 8)
                 (if (= (ldb (byte 2 6) sh) 2)
                     (setf (rtl8139-ee-out r) (aref (rtl8139-eeprom r) (logand sh #x3F))
                           (rtl8139-ee-state r) 2 (rtl8139-ee-bits r) 16)
                     (setf (rtl8139-ee-state r) 0)))))
            ((= (rtl8139-ee-state r) 2)
             (if (> (rtl8139-ee-bits r) 0)
                 (setf (rtl8139-ee-bits r) (- (rtl8139-ee-bits r) 1)
                       (rtl8139-ee-out r) (logand (ash (rtl8139-ee-out r) 1) #x1FFFF))
                 (setf (rtl8139-ee-state r) 0 (rtl8139-ee-out r) 0))))))
    (setf (rtl8139-ee-old-sk r) sk)
    ;; Bit 16 holds the shifted-out MSB after each rising SK edge (dummy 0 before first data clock)
    (let ((do-bit (if (and (= (rtl8139-ee-state r) 2) (logbitp 16 (rtl8139-ee-out r))) 1 0)))
      (declare (type u32 do-bit))
      (setf (rtl8139-cfg9346 r) (dpb (logior (logand byte #xFE) do-bit) (byte 8 0) (rtl8139-cfg9346 r)))))
  nil)

;;; ---- Receive path ([RTL8139] 6.3) -----------------------------------------------------------

(defun rtl8139-receive (r buf len)
  "Deliver Ethernet frame BUF[0..LEN) into RTL8139 RX ring -> 1 accepted, 0 dropped."
  (declare (type rtl8139 r) (type (simple-array u8 (4096)) buf) (type u32 len))
  ;; CR.RE is bit 3 of CR (bit 27 of erbcr-cr)
  (when (or (not (logbitp 27 (rtl8139-erbcr-cr r))) (< len 6) (> len (- +rtl-max-pkt+ 4)))
    (return-from rtl8139-receive 0))
  (let ((rcr (rtl8139-rcr r)) (hdr-flags +rx-rok+) (accept 0))
    (declare (type u32 rcr hdr-flags accept))
    (let ((bcast (and (= (aref buf 0) #xFF) (= (aref buf 1) #xFF) (= (aref buf 2) #xFF)
                      (= (aref buf 3) #xFF) (= (aref buf 4) #xFF) (= (aref buf 5) #xFF)))
          (mcast (logbitp 0 (aref buf 0)))
          (pmatch (and (= (logior (aref buf 0) (ash (aref buf 1) 8)
                                  (ash (aref buf 2) 16) (ash (aref buf 3) 24))
                          (rtl8139-idr03 r))
                       (= (logior (aref buf 4) (ash (aref buf 5) 8))
                          (logand (rtl8139-idr45 r) #xFFFF)))))
      (cond
        (bcast
         (setq hdr-flags (logior hdr-flags +rx-bar+))
         (when (or (logbitp 3 rcr) (logbitp 0 rcr)) (setq accept 1)))
        (mcast
         (setq hdr-flags (logior hdr-flags +rx-mar+))
         (when (logbitp 0 rcr) (setq accept 1))
         (when (and (= accept 0) (logbitp 2 rcr))
           (let ((h (rtl-mcast-hash buf)))
             (declare (type u32 h))
             (when (logbitp (logand h 31) (if (< h 32) (rtl8139-mar03 r) (rtl8139-mar47 r)))
               (setq accept 1)))))
        (pmatch
         (setq hdr-flags (logior hdr-flags +rx-pam+))
         (when (or (logbitp 1 rcr) (logbitp 0 rcr)) (setq accept 1)))
        (t
         (when (logbitp 0 rcr) (setq accept 1)))))
    (when (= accept 0) (return-from rtl8139-receive 0))
    (let* ((rsize (rtl-ring-size rcr))
           (wrap-p (logbitp 7 rcr))
           (capr (logand (rtl8139-capr-cbr r) #xFFFF))
           (cbr (ldb (byte 16 16) (rtl8139-capr-cbr r)))
           (read-pos (mod (logand (+ capr 16) #xFFFF) rsize))
           (used (if (>= cbr read-pos) (- cbr read-pos) (+ (- rsize read-pos) cbr)))
           (pkt-len (+ len 4))            ; payload + 4-byte FCS
           (need (logand (+ 4 pkt-len 3) #xFFFFFFFC)))
      (declare (type u32 rsize capr cbr read-pos used pkt-len need))
      (when (>= (+ used need) rsize)
        (setf (rtl8139-mpc r) (logand (+ (rtl8139-mpc r) 1) #xFFFFFF))
        (rtl-raise-irq r +isr-rxovw+)
        (return-from rtl8139-receive 0))
      (let ((base (rtl8139-rbstart r))
            (crc (rtl-crc32 buf len))
            (pos cbr))
        (declare (type u64 base) (type u32 crc pos))
        ;; Write 4-byte RTL8139 RX header (status lo/hi, pkt-len lo/hi)
        (let ((hdr (logior hdr-flags (ash pkt-len 16))))
          (declare (type u32 hdr))
          (dotimes (i 4)
            (let ((off (if wrap-p pos (mod pos rsize))))
              (declare (type u32 off))
              (rtl8139-dma-write8 r (+ base off) (logand (ash hdr (- (* 8 i))) #xFF)))
            (setq pos (+ pos 1))))
        ;; Write payload + 4-byte FCS
        (dotimes (i pkt-len)
          (let ((off (if wrap-p pos (mod pos rsize)))
                (byte (if (< i len) (aref buf i) (logand (ash crc (- (* 8 (- i len)))) #xFF))))
            (declare (type u32 off byte))
            (rtl8139-dma-write8 r (+ base off) byte))
          (setq pos (+ pos 1)))
        ;; Advance CBR aligned to 4 bytes, modulo ring size
        (let ((new-cbr (mod (logand (+ pos 3) #xFFFFFFFC) rsize)))
          (declare (type u32 new-cbr))
          (setf (rtl8139-capr-cbr r) (dpb new-cbr (byte 16 16) (rtl8139-capr-cbr r))))
        (rtl-update-bufe r)
        (setf (rtl8139-rx-frames r) (+ (rtl8139-rx-frames r) 1))
        (rtl-raise-irq r +isr-rok+)
        1))))

;;; ---- Transmit path ([RTL8139] 6.2) ----------------------------------------------------------

(defun rtl-tx-desc (r idx)
  "Transmit descriptor IDX (0..3) when OWN=0 and CR.TE=1."
  (declare (type rtl8139 r) (type u32 idx))
  (let ((tsd (aref (rtl8139-tsd r) idx)))
    (declare (type u32 tsd))
    (when (and (logbitp 26 (rtl8139-erbcr-cr r)) (not (logbitp 13 tsd)))
      (let ((size (min (logand tsd #x1FFF) +rtl-max-pkt+))
            (pa (aref (rtl8139-tsad r) idx))
            (buf (rtl8139-tx-buf r)))
        (declare (type u32 size) (type u64 pa) (type (simple-array u8 (4096)) buf))
        (dotimes (i size)
          (setf (aref buf i) (rtl8139-dma-read8 r (+ pa i))))
        (when (< size 60)
          (loop while (< size 60) do
            (setf (aref buf size) 0)
            (setq size (+ size 1))))
        (setf (aref (rtl8139-tsd r) idx) (logior tsd #x0000A000) ; OWN | TOK
              (rtl8139-tx-frames r) (+ (rtl8139-tx-frames r) 1))
        (rtl8139-tx-hook r size)
        ;; Internal loopback when TCR.LBK (18:17) != 0
        (when (/= (ldb (byte 2 17) (rtl8139-tcr r)) 0)
          (rtl8139-receive r buf size))
        (rtl-raise-irq r +isr-tok+))))
  nil)

;;; ---- Reset & MAC configuration --------------------------------------------------------------

(defun rtl-soft-reset (r)
  "Software reset (CR.RST, [RTL8139] 5.7)."
  (declare (type rtl8139 r))
  (dotimes (i 4) (setf (aref (rtl8139-tsd r) i) #x2000 (aref (rtl8139-tsad r) i) 0))
  (setf (rtl8139-erbcr-cr r) #x01000000   ; BUFE=1, TE=0, RE=0, RST=0
        (rtl8139-capr-cbr r) #x0000FFF0
        (rtl8139-imr-isr r) 0
        (rtl8139-tcr r) #x74000000
        (rtl8139-rcr r) 0
        (rtl8139-tctr r) 0
        (rtl8139-mpc r) 0
        (rtl8139-timerint r) 0
        (rtl8139-bmcr r) #x3100
        (rtl8139-bmsr r) #x782D
        (rtl8139-anar r) #x05E1
        (rtl8139-anlpar r) #x05E1
        (rtl8139-aner r) #x0001)
  (rtl-irq-update r)
  nil)

(defun rtl8139-set-mac (r b0 b1 b2 b3 b4 b5)
  "Set 6-byte Ethernet MAC address in IDR0..5 and EEPROM."
  (declare (type rtl8139 r) (type u32 b0 b1 b2 b3 b4 b5))
  (let ((m (rtl8139-mac r)))
    (declare (type (simple-array u8 (6)) m))
    (setf (aref m 0) (logand b0 #xFF) (aref m 1) (logand b1 #xFF)
          (aref m 2) (logand b2 #xFF) (aref m 3) (logand b3 #xFF)
          (aref m 4) (logand b4 #xFF) (aref m 5) (logand b5 #xFF)))
  (setf (rtl8139-idr03 r) (logior (logand b0 #xFF) (ash (logand b1 #xFF) 8)
                                  (ash (logand b2 #xFF) 16) (ash (logand b3 #xFF) 24))
        (rtl8139-idr45 r) (logior (logand b4 #xFF) (ash (logand b5 #xFF) 8)))
  (rtl-eeprom-init r))

;;; ---- Declarative Register Map ([RTL8139] Section 5) -----------------------------------------

(defun rtl-tsad-summary (r)
  "Compute 16-bit TSAD summary register at 60h (OWN0..3, TABT0..3, TUN0..3, TOK0..3)."
  (declare (type rtl8139 r))
  (let ((s 0))
    (declare (type u32 s))
    (dotimes (i 4)
      (let ((tsd (aref (rtl8139-tsd r) i)))
        (declare (type u32 tsd))
        (when (logbitp 13 tsd) (setq s (logior s (ash 1 i))))
        (when (logbitp 30 tsd) (setq s (logior s (ash 1 (+ 4 i)))))
        (when (logbitp 14 tsd) (setq s (logior s (ash 1 (+ 8 i)))))
        (when (logbitp 15 tsd) (setq s (logior s (ash 1 (+ 12 i)))))))
    s))

(defdevice rtl8139 :size #x100 :width 32 :order :le :lanes t :state (rtl8139 r :declared t)
  :rest (dev-read r off)
  :rest-write ((dev-store r off v mask)))

(defdevreg rtl8139 idr03 #x00 :place (rtl8139-idr03 r) :access :ro
  :write ((when (= (ldb (byte 2 6) (rtl8139-cfg9346 r)) 3)
            (setf (rtl8139-idr03 r) v))))
(defdevreg rtl8139 idr45 #x04 :place (rtl8139-idr45 r) :access :ro
  :write ((when (= (ldb (byte 2 6) (rtl8139-cfg9346 r)) 3)
            (setf (rtl8139-idr45 r) (logand v #xFFFF)))))
(defdevreg rtl8139 mar03 #x08 :place (rtl8139-mar03 r))
(defdevreg rtl8139 mar47 #x0C :place (rtl8139-mar47 r))
(defdevreg rtl8139 tsd (#x10 :count 4 :stride 4) :place (aref (rtl8139-tsd r) i)
  :write ((rtl-tx-desc r i)))
(defdevreg rtl8139 tsad (#x20 :count 4 :stride 4) :place (aref (rtl8139-tsad r) i))
(defdevreg rtl8139 rbstart #x30 :place (rtl8139-rbstart r))
(defdevreg rtl8139 erbcr-cr #x34 :place (rtl8139-erbcr-cr r) :reset #x01000000
  :fields ((erbcr 0 16 :ro) (ersr 16 8 :ro) (bufe 24 1 :ro) (rsv0 25 1 :ro)
           (te 26 1) (re 27 1) (rst 28 1 :act ((rtl-soft-reset r))) (rsv1 29 3 :ro)))
(defdevreg rtl8139 capr-cbr #x38 :place (rtl8139-capr-cbr r) :reset #x0000FFF0
  :fields ((capr 0 16) (cbr 16 16 :ro))
  :write ((rtl-update-bufe r)))
(defdevreg rtl8139 imr-isr #x3C :place (rtl8139-imr-isr r)
  :fields ((imr 0 16) (isr 16 16 :w1c))
  :write ((rtl-irq-update r)))
(defdevreg rtl8139 tcr #x40 :place (rtl8139-tcr r) :reset #x74000000
  :fields ((clrabt 0 1) (rsv0 1 3 :ro) (txrr 4 4) (mxdma 8 3) (rsv1 11 5 :ro)
           (crc 16 1) (lbk 17 2) (rsv2 19 3 :ro) (hwver-b 22 2 :ro) (ifg 24 2) (hwver-a 26 6 :ro)))
(defdevreg rtl8139 rcr #x44 :place (rtl8139-rcr r))
(defdevreg rtl8139 tctr #x48 :place (rtl8139-tctr r) :access :ro
  :write ((setf (rtl8139-tctr r) 0)))
(defdevreg rtl8139 mpc #x4C :place (rtl8139-mpc r) :access :ro
  :write ((setf (rtl8139-mpc r) 0)))
(defdevreg rtl8139 cfg9346 #x50 :place (rtl8139-cfg9346 r)
  :write ((when (/= (logand mask #xFF) 0) (rtl-9346-write r (logand v #xFF)))))
(defdevreg rtl8139 timerint #x54 :place (rtl8139-timerint r))
(defdevreg rtl8139 msr-cfg #x58 :place (rtl8139-msr-cfg r)
  :fields ((msr-ro 0 6 :ro) (msr-rw 6 2) (cfg3 8 8) (cfg4 16 8) (rsv 24 8 :ro)))
(defdevreg rtl8139 mulint-rerid #x5C :place (rtl8139-mulint-rerid r) :reset #x00100000
  :fields ((mulint 0 12) (rsv0 12 4 :ro) (rerid 16 8 :ro) (rsv1 24 8 :ro)))
(defdevreg rtl8139 tsad-bmcr #x60 :access :ro
  :read (logior (rtl-tsad-summary r) (ash (rtl8139-bmcr r) 16))
  :write ((when (/= (logand mask #xFFFF0000) 0)
            (let ((nb (ldb (byte 16 16) v)))
              (declare (type u32 nb))
              (setf (rtl8139-bmcr r) (if (logbitp 15 nb) #x3100 (logand nb #x7FFF)))))))
(defdevreg rtl8139 bmsr-anar #x64 :access :ro
  :read (logior (rtl8139-bmsr r) (ash (rtl8139-anar r) 16))
  :write ((when (/= (logand mask #xFFFF0000) 0)
            (setf (rtl8139-anar r) (ldb (byte 16 16) v)))))
(defdevreg rtl8139 anlpar-aner #x68 :access :ro
  :read (logior (rtl8139-anlpar r) (ash (rtl8139-aner r) 16)))

(define-device-access rtl8139 :read rtl8139-read :write rtl8139-write
  :parts (rtl8139-read-part rtl8139-write-part))

(defun rtl8139-reset (r)
  "Full power-on reset of the RTL8139 controller."
  (declare (type rtl8139 r))
  (dev-reset r)
  (setf (rtl8139-mar03 r) 0 (rtl8139-mar47 r) 0 (rtl8139-rbstart r) 0
        (rtl8139-cfg9346 r) 0 (rtl8139-msr-cfg r) 0 (rtl8139-mulint-rerid r) #x00100000
        (rtl8139-ee-state r) 0 (rtl8139-ee-bits r) 0 (rtl8139-ee-shift r) 0
        (rtl8139-ee-out r) 0 (rtl8139-ee-old-sk r) 0
        (rtl8139-tx-frames r) 0 (rtl8139-rx-frames r) 0)
  (when (and (= (aref (rtl8139-mac r) 0) 0) (= (aref (rtl8139-mac r) 1) 0)
             (= (aref (rtl8139-mac r) 2) 0) (= (aref (rtl8139-mac r) 3) 0)
             (= (aref (rtl8139-mac r) 4) 0) (= (aref (rtl8139-mac r) 5) 0))
    (rtl8139-set-mac r #x52 #x54 #x00 #x12 #x34 #x57))
  (rtl-eeprom-init r)
  (rtl-soft-reset r))
