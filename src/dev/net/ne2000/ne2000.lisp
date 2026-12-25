;;;; ne2000.lisp - National Semiconductor DP8390D / Novell NE2000 Ethernet NIC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; National Semiconductor DP8390D/NS32490D NIC Network Interface Controller
;;;; Datasheet (June 1995) ([DP8390]), Sections "Register Descriptions",
;;;; "Remote DMA", "Packet Reception", and "Packet Transmission".
;;;; Page 3 configuration registers follow the Realtek RTL8029AS NE2000-PCI
;;;; convention *(unverified)*.
;;;;
;;;; 32-byte I/O port window (00h..1Fh):
;;;;   00h..0Fh  DP8390 core registers banked by CR.PS (bits 7:6) across Pages 0..3
;;;;   10h       NE2000 Remote DMA Data Port (8-, 16-, or 32-bit access)
;;;;   1Fh       NE2000 Reset Port (read resets controller, sets ISR.RST)
;;;;
;;;; On-card memory:
;;;;   0000h..001Fh  32-byte PROM (6-byte MAC + 57h 57h signature, each byte doubled)
;;;;   4000h..7FFFh  16 KiB packet SRAM (64 pages of 256 bytes, pages 40h..7Fh)
;;;;
;;;; Not described yet: 8-bit NE1000 mode (only 16-bit NE2000 SRAM map 4000h..7FFFh),
;;;; Send Packet (CR.RD=011b) auto-dequeue, and collision/carrier-sense errors.

(in-package :dev.net.ne2000)

(defconstant +ne-sram-base+ #x4000)
(defconstant +ne-sram-size+ 16384)
(defconstant +ne-max-pkt+ 2048)

;; CR bits ([DP8390] Command Register)
(defconstant +cr-stp+ #x01)
(defconstant +cr-sta+ #x02)
(defconstant +cr-txp+ #x04)

;; ISR / IMR bits ([DP8390] Interrupt Status / Mask Registers)
(defconstant +isr-prx+ #x01)              ; Packet Received
(defconstant +isr-ptx+ #x02)              ; Packet Transmitted
(defconstant +isr-rxe+ #x04)              ; Receive Error
(defconstant +isr-txe+ #x08)              ; Transmit Error
(defconstant +isr-ovw+ #x10)              ; Overwrite Warning
(defconstant +isr-cnt+ #x20)              ; Counter Overflow
(defconstant +isr-rdc+ #x40)              ; Remote DMA Complete
(defconstant +isr-rst+ #x80)              ; Reset Status

;; RSR bits ([DP8390] Receive Status Register)
(defconstant +rsr-prx+ #x01)              ; Packet Received Intact
(defconstant +rsr-phy+ #x20)              ; Physical/Multicast Address (1=multicast/bcast)

;; TSR bits ([DP8390] Transmit Status Register)
(defconstant +tsr-ptx+ #x01)              ; Packet Transmitted

(defstruct (ne2000 (:include dev))
  (cr #x21 :type u32)                     ; STP=1, RD=100b (abort/complete)
  ;; Page 0 registers
  (pstart #x40 :type u32)
  (pstop #x80 :type u32)
  (bnry #x40 :type u32)
  (tpsr 0 :type u32)
  (tbcr 0 :type u32)
  (isr #x80 :type u32)                    ; RST=1 after reset
  (imr 0 :type u32)
  (rsar 0 :type u32)
  (rbcr 0 :type u32)
  (rcr 0 :type u32)
  (tcr 0 :type u32)
  (dcr 0 :type u32)
  (tsr 0 :type u32)
  (rsr 0 :type u32)
  (clda 0 :type u32)
  (cntr0 0 :type u32)
  (cntr1 0 :type u32)
  (cntr2 0 :type u32)
  ;; Page 1 registers
  (par (make-array 6 :element-type 'u8 :initial-element 0) :type (simple-array u8 (6)))
  (curr #x40 :type u32)
  (mar (make-array 8 :element-type 'u8 :initial-element 0) :type (simple-array u8 (8)))
  ;; Page 3 registers (RTL8029AS, *(unverified)*)
  (cr9346 0 :type u32)
  (cfg0 0 :type u32)
  (cfg1 0 :type u32)
  (cfg2 0 :type u32)
  (cfg3 0 :type u32)
  ;; On-card PROM (32B) and 16 KiB SRAM (4000h..7FFFh)
  (mac (make-array 6 :element-type 'u8 :initial-element 0) :type (simple-array u8 (6)))
  (prom (make-array 32 :element-type 'u8 :initial-element 0) :type (simple-array u8 (32)))
  (sram (make-array 16384 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16384)))
  ;; TX staging buffer & counters
  (tx-buf (make-array 2048 :element-type 'u8 :initial-element 0) :type (simple-array u8 (2048)))
  (tx-frames 0 :type u64)
  (rx-frames 0 :type u64))

(declaim (notinline ne2000-tx-hook))

(defun ne2000-tx-hook (n len)
  "Called when a TX frame of LEN bytes is ready in (ne2000-tx-buf n)."
  (declare (type ne2000 n) (type u32 len) (ignore n len))
  nil)

;;; ---- Helpers & Interrupts -------------------------------------------------------------------

(defun ne-ps (n)
  (declare (type ne2000 n))
  (ldb (byte 2 6) (ne2000-cr n)))

(defun ne-irq-update (n)
  (declare (type ne2000 n))
  (setf (dev-irq n) (if (/= (logand (ne2000-isr n) (ne2000-imr n) #x7F) 0) 1 0))
  nil)

(defun ne2000-line (n)
  (declare (type ne2000 n))
  (dev-irq n))

(defun ne-sram-read8 (n addr)
  "Read 1 byte from NE2000 internal address space (PROM 0000h..001Fh, SRAM 4000h..7FFFh)."
  (declare (type ne2000 n) (type u32 addr))
  (let ((a (logand addr #xFFFF)))
    (declare (type u32 a))
    (cond
      ((< a 32) (aref (ne2000-prom n) a))
      ((and (>= a +ne-sram-base+) (< a (+ +ne-sram-base+ +ne-sram-size+)))
       (aref (ne2000-sram n) (- a +ne-sram-base+)))
      (t #xFF))))

(defun ne-sram-write8 (n addr v)
  "Write 1 byte V to NE2000 internal 16 KiB SRAM (4000h..7FFFh)."
  (declare (type ne2000 n) (type u32 addr v))
  (let ((a (logand addr #xFFFF)))
    (declare (type u32 a))
    (when (and (>= a +ne-sram-base+) (< a (+ +ne-sram-base+ +ne-sram-size+)))
      (setf (aref (ne2000-sram n) (- a +ne-sram-base+)) (logand v #xFF))))
  nil)

(defun ne-crc32 (buf len)
  (declare (type (simple-array u8 (2048)) buf) (type u32 len))
  (let ((crc #xFFFFFFFF))
    (declare (type u32 crc))
    (dotimes (i len)
      (setq crc (logxor crc (aref buf i)))
      (dotimes (b 8)
        (if (logbitp 0 crc)
            (setq crc (logxor (ash crc -1) #xEDB88320))
            (setq crc (ash crc -1)))))
    (wrap 32 (lognot crc))))

(defun ne-mcast-hash (buf)
  "DP8390 6-bit multicast hash: top 6 bits of big-endian CRC-32 over 6-byte destination MAC."
  (declare (type (simple-array u8 (2048)) buf))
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

;;; ---- Remote DMA Data Port (10h) ([DP8390] Remote DMA) ---------------------------------------

(defun ne-dma-advance (n bytes)
  (declare (type ne2000 n) (type u32 bytes))
  (let ((rsar (logand (+ (ne2000-rsar n) bytes) #xFFFF))
        (rbcr (ne2000-rbcr n)))
    (declare (type u32 rsar rbcr))
    ;; Wrap RSAR inside ring when at PSTOP
    (when (and (> (ne2000-pstop n) (ne2000-pstart n))
               (= rsar (ash (ne2000-pstop n) 8)))
      (setq rsar (ash (ne2000-pstart n) 8)))
    (setf (ne2000-rsar n) rsar)
    (if (<= rbcr bytes)
        (progn (setf (ne2000-rbcr n) 0
                     (ne2000-isr n) (logior (ne2000-isr n) +isr-rdc+))
               (ne-irq-update n))
        (setf (ne2000-rbcr n) (- rbcr bytes))))
  nil)

(defun ne-data-read (n size)
  (declare (type ne2000 n) (type u32 size))
  (let ((rsar (ne2000-rsar n)) (val 0))
    (declare (type u32 rsar val))
    (dotimes (i size)
      (setq val (logior val (ash (ne-sram-read8 n (+ rsar i)) (* 8 i)))))
    (ne-dma-advance n size)
    val))

(defun ne-data-write (n size word)
  (declare (type ne2000 n) (type u32 size word))
  (let ((rsar (ne2000-rsar n)))
    (declare (type u32 rsar))
    (dotimes (i size)
      (ne-sram-write8 n (+ rsar i) (logand (ash word (- (* 8 i))) #xFF)))
    (ne-dma-advance n size))
  nil)

;;; ---- Receive & Transmit ([DP8390] Packet Reception / Transmission) --------------------------

(defun ne2000-receive (n buf len)
  "Deliver incoming Ethernet frame BUF[0..LEN) into DP8390 SRAM ring -> 1 accepted, 0 dropped."
  (declare (type ne2000 n) (type (simple-array u8 (2048)) buf) (type u32 len))
  (when (or (logbitp 0 (ne2000-cr n)) (not (logbitp 1 (ne2000-cr n)))
            (logbitp 5 (ne2000-rcr n))    ; RCR.MON monitor mode
            (< len 6) (> len (- +ne-max-pkt+ 8)))
    (return-from ne2000-receive 0))
  (let ((rcr (ne2000-rcr n)) (rsr +rsr-prx+) (accept 0))
    (declare (type u32 rcr rsr accept))
    (let ((bcast (and (= (aref buf 0) #xFF) (= (aref buf 1) #xFF) (= (aref buf 2) #xFF)
                      (= (aref buf 3) #xFF) (= (aref buf 4) #xFF) (= (aref buf 5) #xFF)))
          (mcast (logbitp 0 (aref buf 0)))
          (pmatch (and (= (aref buf 0) (aref (ne2000-par n) 0))
                       (= (aref buf 1) (aref (ne2000-par n) 1))
                       (= (aref buf 2) (aref (ne2000-par n) 2))
                       (= (aref buf 3) (aref (ne2000-par n) 3))
                       (= (aref buf 4) (aref (ne2000-par n) 4))
                       (= (aref buf 5) (aref (ne2000-par n) 5)))))
      (cond
        (bcast
         (setq rsr (logior rsr +rsr-phy+))
         (when (or (logbitp 2 rcr) (logbitp 4 rcr)) (setq accept 1)))
        (mcast
         (setq rsr (logior rsr +rsr-phy+))
         (when (logbitp 4 rcr) (setq accept 1))
         (when (and (= accept 0) (logbitp 3 rcr))
           (let ((h (ne-mcast-hash buf)))
             (declare (type u32 h))
             (when (logbitp (logand h 7) (aref (ne2000-mar n) (ash h -3)))
               (setq accept 1)))))
        (pmatch (setq accept 1))
        (t (when (logbitp 4 rcr) (setq accept 1)))))
    (when (= accept 0) (return-from ne2000-receive 0))
    (let* ((pstart (ne2000-pstart n))
           (pstop (ne2000-pstop n))
           (curr (ne2000-curr n))
           (bnry (ne2000-bnry n))
           (pkt-len (max len 60))
           (total (+ 4 pkt-len 4))        ; 4-byte DP8390 hdr + payload + 4-byte FCS
           (pages (ash (+ total 255) -8)))
      (declare (type u32 pstart pstop curr bnry pkt-len total pages))
      (when (or (>= pstart pstop) (< pstart #x40) (> pstop #x80))
        (return-from ne2000-receive 0))
      (let* ((ring-pages (- pstop pstart))
             (avail (cond ((= curr bnry) ring-pages)
                          ((> bnry curr) (- bnry curr))
                          (t (+ (- pstop curr) (- bnry pstart))))))
        (declare (type u32 ring-pages avail))
        (when (<= avail pages)
          (setf (ne2000-isr n) (logior (ne2000-isr n) +isr-ovw+))
          (ne-irq-update n)
          (return-from ne2000-receive 0))
        (let* ((next-page (+ curr pages))
               (wrapped-next (if (>= next-page pstop) (+ pstart (- next-page pstop)) next-page))
               (crc (ne-crc32 buf len))
               (addr (ash curr 8)))
          (declare (type u32 next-page wrapped-next crc addr))
          ;; 4-byte DP8390 RX header: RSR, next page, total-lo, total-hi
          (ne-sram-write8 n addr rsr)
          (ne-sram-write8 n (+ addr 1) wrapped-next)
          (ne-sram-write8 n (+ addr 2) (logand total #xFF))
          (ne-sram-write8 n (+ addr 3) (logand (ash total -8) #xFF))
          ;; Payload + pad + 4-byte FCS
          (let ((off 4))
            (declare (type u32 off))
            (dotimes (i (+ pkt-len 4))
              (let ((cur-addr (+ addr off))
                    (byte (cond ((< i len) (aref buf i))
                                ((< i pkt-len) 0)
                                (t (logand (ash crc (- (* 8 (- i pkt-len)))) #xFF)))))
                (declare (type u32 cur-addr byte))
                (when (>= cur-addr (ash pstop 8))
                  (setq cur-addr (+ (ash pstart 8) (- cur-addr (ash pstop 8)))))
                (ne-sram-write8 n cur-addr byte))
              (setq off (+ off 1))))
          (setf (ne2000-curr n) wrapped-next
                (ne2000-rsr n) rsr
                (ne2000-isr n) (logior (ne2000-isr n) +isr-prx+)
                (ne2000-rx-frames n) (+ (ne2000-rx-frames n) 1))
          (ne-irq-update n)
          1)))))

(defun ne-transmit (n)
  "Transmit packet from SRAM at TPSR*256 of length TBCR ([DP8390])."
  (declare (type ne2000 n))
  (let ((len (min (ne2000-tbcr n) +ne-max-pkt+))
        (base (ash (ne2000-tpsr n) 8))
        (buf (ne2000-tx-buf n)))
    (declare (type u32 len base) (type (simple-array u8 (2048)) buf))
    (when (> len 0)
      (dotimes (i len)
        (setf (aref buf i) (ne-sram-read8 n (+ base i))))
      (setf (ne2000-tsr n) +tsr-ptx+
            (ne2000-tx-frames n) (+ (ne2000-tx-frames n) 1))
      (ne2000-tx-hook n len)
      (when (/= (ldb (byte 2 1) (ne2000-tcr n)) 0) ; TCR.LB loopback
        (ne2000-receive n buf len)))
    (setf (ne2000-cr n) (logand (ne2000-cr n) (lognot +cr-txp+))
          (ne2000-isr n) (logior (ne2000-isr n) +isr-ptx+))
    (ne-irq-update n))
  nil)

(defun ne-cr-write (n v)
  (declare (type ne2000 n) (type u32 v))
  (let ((nv (logand v #xFF)))
    (declare (type u32 nv))
    (setf (ne2000-cr n) nv)
    (when (logbitp 0 nv)                  ; STP: enter stop mode
      (setf (ne2000-cr n) (logand nv (lognot +cr-sta+))
            (ne2000-isr n) (logior (ne2000-isr n) +isr-rst+)))
    (when (and (logbitp 1 nv) (not (logbitp 0 nv)))
      (setf (ne2000-isr n) (logand (ne2000-isr n) (lognot +isr-rst+))))
    ;; RD = 1xxb aborts/completes remote DMA
    (when (logbitp 5 nv) (setf (ne2000-rbcr n) 0))
    (when (and (logbitp 2 nv) (logbitp 1 nv) (not (logbitp 0 nv)))
      (ne-transmit n))
    (ne-irq-update n))
  nil)

(defun ne-soft-reset (n)
  (declare (type ne2000 n))
  (setf (ne2000-cr n) #x21 (ne2000-isr n) +isr-rst+ (ne2000-imr n) 0
        (ne2000-rsar n) 0 (ne2000-rbcr n) 0 (ne2000-tsr n) 0 (ne2000-rsr n) 0
        (ne2000-clda n) 0 (ne2000-cntr0 n) 0 (ne2000-cntr1 n) 0 (ne2000-cntr2 n) 0)
  (ne-irq-update n)
  nil)

(defun ne2000-set-mac (n b0 b1 b2 b3 b4 b5)
  "Configure 6-byte Ethernet MAC address and populate 32-byte doubled PROM."
  (declare (type ne2000 n) (type u32 b0 b1 b2 b3 b4 b5))
  (let ((m (ne2000-mac n)) (p (ne2000-prom n)))
    (declare (type (simple-array u8 (6)) m) (type (simple-array u8 (32)) p))
    (setf (aref m 0) (logand b0 #xFF) (aref m 1) (logand b1 #xFF)
          (aref m 2) (logand b2 #xFF) (aref m 3) (logand b3 #xFF)
          (aref m 4) (logand b4 #xFF) (aref m 5) (logand b5 #xFF))
    (dotimes (i 32) (setf (aref p i) 0))
    ;; NE2000 16-bit PROM: each byte doubled for word-mode reads, ending with 0x57 0x57
    (dotimes (i 6)
      (setf (aref p (* 2 i)) (aref m i) (aref p (+ (* 2 i) 1)) (aref m i)))
    (setf (aref p 28) #x57 (aref p 29) #x57 (aref p 30) #x57 (aref p 31) #x57))
  nil)

;;; ---- Declarative 4-Page DP8390 / NE2000 Port Map ([DP8390]) ---------------------------------

(defdevice ne2000 :size #x20 :width 32 :order :le :ports t :state (ne2000 n :declared t)
  :rest #xFF)

;; Offset 00h: Command Register (visible in all pages)
(defdevreg ne2000 cr #x00 :place (ne2000-cr n) :access :ro :reset #x21
  :write ((ne-cr-write n v)))

;; Page 0 Read (01h..0Fh, :when (= (ne-ps n) 0) :access :ro)
(defdevreg ne2000 p0-clda0 #x01 :when (= (ne-ps n) 0) :access :ro :read (logand (ne2000-clda n) #xFF))
(defdevreg ne2000 p0-clda1 #x02 :when (= (ne-ps n) 0) :access :ro :read (ldb (byte 8 8) (ne2000-clda n)))
(defdevreg ne2000 p0-bnry-r #x03 :when (= (ne-ps n) 0) :access :ro :read (ne2000-bnry n))
(defdevreg ne2000 p0-tsr   #x04 :when (= (ne-ps n) 0) :access :ro :read (ne2000-tsr n))
(defdevreg ne2000 p0-ncr   #x05 :when (= (ne-ps n) 0) :access :ro :read 0)
(defdevreg ne2000 p0-fifo  #x06 :when (= (ne-ps n) 0) :access :ro :read 0)
(defdevreg ne2000 p0-isr-r #x07 :when (= (ne-ps n) 0) :access :ro :read (ne2000-isr n))
(defdevreg ne2000 p0-crda0 #x08 :when (= (ne-ps n) 0) :access :ro :read (logand (ne2000-rsar n) #xFF))
(defdevreg ne2000 p0-crda1 #x09 :when (= (ne-ps n) 0) :access :ro :read (ldb (byte 8 8) (ne2000-rsar n)))
(defdevreg ne2000 p0-id0   #x0A :when (= (ne-ps n) 0) :access :ro :read #x50)
(defdevreg ne2000 p0-id1   #x0B :when (= (ne-ps n) 0) :access :ro :read #x43)
(defdevreg ne2000 p0-rsr   #x0C :when (= (ne-ps n) 0) :access :ro :read (ne2000-rsr n))
(defdevreg ne2000 p0-cntr0 #x0D :when (= (ne-ps n) 0) :access :ro :read-acts t
  :read (let ((v (ne2000-cntr0 n))) (declare (type u32 v)) (setf (ne2000-cntr0 n) 0) v))
(defdevreg ne2000 p0-cntr1 #x0E :when (= (ne-ps n) 0) :access :ro :read-acts t
  :read (let ((v (ne2000-cntr1 n))) (declare (type u32 v)) (setf (ne2000-cntr1 n) 0) v))
(defdevreg ne2000 p0-cntr2 #x0F :when (= (ne-ps n) 0) :access :ro :read-acts t
  :read (let ((v (ne2000-cntr2 n))) (declare (type u32 v)) (setf (ne2000-cntr2 n) 0) v))

;; Page 0 Write (01h..0Fh, :when (= (ne-ps n) 0) :access :wo)
(defdevreg ne2000 p0-pstart #x01 :when (= (ne-ps n) 0) :access :wo :place (ne2000-pstart n) :keep #xFF)
(defdevreg ne2000 p0-pstop  #x02 :when (= (ne-ps n) 0) :access :wo :place (ne2000-pstop n) :keep #xFF)
(defdevreg ne2000 p0-bnry-w #x03 :when (= (ne-ps n) 0) :access :wo :place (ne2000-bnry n) :keep #xFF)
(defdevreg ne2000 p0-tpsr   #x04 :when (= (ne-ps n) 0) :access :wo :place (ne2000-tpsr n) :keep #xFF)
(defdevreg ne2000 p0-tbcr0  #x05 :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-tbcr n) (dpb (logand v #xFF) (byte 8 0) (ne2000-tbcr n)))))
(defdevreg ne2000 p0-tbcr1  #x06 :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-tbcr n) (dpb (logand v #xFF) (byte 8 8) (ne2000-tbcr n)))))
(defdevreg ne2000 p0-isr-w  #x07 :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-isr n) (logand (ne2000-isr n) (wrap 32 (lognot (logand v #x7F)))))
          (ne-irq-update n)))
(defdevreg ne2000 p0-rsar0  #x08 :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-rsar n) (dpb (logand v #xFF) (byte 8 0) (ne2000-rsar n)))))
(defdevreg ne2000 p0-rsar1  #x09 :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-rsar n) (dpb (logand v #xFF) (byte 8 8) (ne2000-rsar n)))))
(defdevreg ne2000 p0-rbcr0  #x0A :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-rbcr n) (dpb (logand v #xFF) (byte 8 0) (ne2000-rbcr n)))))
(defdevreg ne2000 p0-rbcr1  #x0B :when (= (ne-ps n) 0) :access :wo
  :write ((setf (ne2000-rbcr n) (dpb (logand v #xFF) (byte 8 8) (ne2000-rbcr n)))))
(defdevreg ne2000 p0-rcr    #x0C :when (= (ne-ps n) 0) :access :wo :place (ne2000-rcr n) :keep #xFF)
(defdevreg ne2000 p0-tcr    #x0D :when (= (ne-ps n) 0) :access :wo :place (ne2000-tcr n) :keep #xFF)
(defdevreg ne2000 p0-dcr    #x0E :when (= (ne-ps n) 0) :access :wo :place (ne2000-dcr n) :keep #xFF)
(defdevreg ne2000 p0-imr    #x0F :when (= (ne-ps n) 0) :access :wo :place (ne2000-imr n) :keep #x7F
  :write ((ne-irq-update n)))

;; Page 1 Read/Write (PAR0..5 at 01h..06h, CURR at 07h, MAR0..7 at 08h..0Fh)
(defmacro def-ne-p1-arrays ()
  `(progn
     ,@(loop for k below 6 collect
         `(defdevreg ne2000 ,(intern (format nil "P1-PAR~D" k) :dev.net.ne2000) ,(+ 1 k)
            :when (= (ne-ps n) 1) :access :ro
            :read (aref (ne2000-par n) ,k)
            :write ((setf (aref (ne2000-par n) ,k) (logand v #xFF)))))
     (defdevreg ne2000 p1-curr #x07 :when (= (ne-ps n) 1) :place (ne2000-curr n) :keep #xFF)
     ,@(loop for k below 8 collect
         `(defdevreg ne2000 ,(intern (format nil "P1-MAR~D" k) :dev.net.ne2000) ,(+ 8 k)
            :when (= (ne-ps n) 1) :access :ro
            :read (aref (ne2000-mar n) ,k)
            :write ((setf (aref (ne2000-mar n) ,k) (logand v #xFF)))))))
(def-ne-p1-arrays)

;; Page 2 Read (diagnostic readback of Page 0 write registers)
(defdevreg ne2000 p2-pstart #x01 :when (= (ne-ps n) 2) :access :ro :read (ne2000-pstart n))
(defdevreg ne2000 p2-pstop  #x02 :when (= (ne-ps n) 2) :access :ro :read (ne2000-pstop n))
(defdevreg ne2000 p2-tpsr   #x04 :when (= (ne-ps n) 2) :access :ro :read (ne2000-tpsr n))
(defdevreg ne2000 p2-rcr    #x0C :when (= (ne-ps n) 2) :access :ro :read (ne2000-rcr n))
(defdevreg ne2000 p2-tcr    #x0D :when (= (ne-ps n) 2) :access :ro :read (ne2000-tcr n))
(defdevreg ne2000 p2-dcr    #x0E :when (= (ne-ps n) 2) :access :ro :read (ne2000-dcr n))
(defdevreg ne2000 p2-imr    #x0F :when (= (ne-ps n) 2) :access :ro :read (ne2000-imr n))

;; Page 3 Read/Write (RTL8029AS NE2000-PCI config registers, *(unverified)*)
(defdevreg ne2000 p3-cr9346 #x01 :when (= (ne-ps n) 3) :place (ne2000-cr9346 n) :keep #xFF)
(defdevreg ne2000 p3-cfg0   #x04 :when (= (ne-ps n) 3) :place (ne2000-cfg0 n) :keep #xFF)
(defdevreg ne2000 p3-cfg1   #x05 :when (= (ne-ps n) 3) :place (ne2000-cfg1 n) :keep #xFF)
(defdevreg ne2000 p3-cfg2   #x06 :when (= (ne-ps n) 3) :place (ne2000-cfg2 n) :keep #xFF)
(defdevreg ne2000 p3-cfg3   #x07 :when (= (ne-ps n) 3) :place (ne2000-cfg3 n) :keep #xFF)

;; NE2000 ASIC Data Port (10h) and Reset Port (1Fh)
(defdevreg ne2000 data-port #x10 :access :ro :read-acts t
  :read (ne-data-read n size)
  :write ((ne-data-write n size v)))
(defdevreg ne2000 reset-port #x1F :access :ro :read-acts t
  :read (progn (ne-soft-reset n) 0)
  :write ((ne-soft-reset n)))

(define-device-access ne2000 :read ne2000-read :write ne2000-write)

(defun ne2000-reset (n)
  "Full power-on reset of the DP8390 / NE2000 NIC."
  (declare (type ne2000 n))
  (dev-reset n)
  (setf (ne2000-pstart n) #x40 (ne2000-pstop n) #x80 (ne2000-bnry n) #x40 (ne2000-curr n) #x40
        (ne2000-tpsr n) 0 (ne2000-tbcr n) 0 (ne2000-rcr n) 0 (ne2000-tcr n) 0 (ne2000-dcr n) 0
        (ne2000-cr9346 n) 0 (ne2000-cfg0 n) 0 (ne2000-cfg1 n) 0 (ne2000-cfg2 n) 0 (ne2000-cfg3 n) 0
        (ne2000-tx-frames n) 0 (ne2000-rx-frames n) 0)
  (dotimes (i 6) (setf (aref (ne2000-par n) i) 0))
  (dotimes (i 8) (setf (aref (ne2000-mar n) i) 0))
  (dotimes (i +ne-sram-size+) (setf (aref (ne2000-sram n) i) 0))
  (when (and (= (aref (ne2000-mac n) 0) 0) (= (aref (ne2000-mac n) 1) 0)
             (= (aref (ne2000-mac n) 2) 0) (= (aref (ne2000-mac n) 3) 0)
             (= (aref (ne2000-mac n) 4) 0) (= (aref (ne2000-mac n) 5) 0))
    (ne2000-set-mac n #x52 #x54 #x00 #x12 #x34 #x58))
  (ne-soft-reset n))
