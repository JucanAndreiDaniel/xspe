;;;; pl011.lisp - ARM PrimeCell PL011 UART: 16-byte TX/RX FIFOs, interrupts, loopback, PrimeCell IDs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PL011] (ARM PrimeCell UART (PL011) Technical Reference Manual,
;;;; ARM DDI 0183G, Chapter 3):
;;;;   000h  UARTDR     Data Register (RX pop + error flags 11:8, TX push)
;;;;   004h  UARTRSR/ECR Receive Status / Error Clear (bits 3:0 OE/BE/PE/FE)
;;;;   018h  UARTFR     Flag Register (TXFE 7, RXFF 6, TXFF 5, RXFE 4, BUSY 3, DCD 2, DSR 1, CTS 0)
;;;;   020h  UARTILPR   IrDA Low-Power Counter (bits 7:0)
;;;;   024h  UARTIBRD   Integer Baud Rate Divisor (bits 15:0)
;;;;   028h  UARTFBRD   Fractional Baud Rate Divisor (bits 5:0)
;;;;   02Ch  UARTLCR_H  Line Control (SPS 7, WLEN 6:5, FEN 4, STP2 3, EPS 2, PEN 1, BRK 0)
;;;;   030h  UARTCR     Control Register (reset 0300h: RXE=1, TXE=1; LBE=7, UARTEN=0)
;;;;   034h  UARTIFLS   Interrupt FIFO Level Select (reset 12h: 1/2 full RX & TX)
;;;;   038h  UARTIMSC   Interrupt Mask Set/Clear (bits 10:0)
;;;;   03Ch  UARTRIS    Raw Interrupt Status (RO)
;;;;   040h  UARTMIS    Masked Interrupt Status (RO: RIS & IMSC)
;;;;   044h  UARTICR    Interrupt Clear (WO: clears bits written 1)
;;;;   048h  UARTDMACR  DMA Control (bits 2:0)
;;;;   FE0h..FECh       UARTPeriphID0..3 (11h, 10h, 14h, 00h for PL011 r1p4)
;;;;   FF0h..FFCh       UARTPCellID0..3  (0Dh, F0h, 05h, B1h)

(in-package :dev.io.pl011)

;; Interrupt bit masks ([PL011] 3.3.10)
(defconstant +pl011-int-rx+ #x010)
(defconstant +pl011-int-tx+ #x020)
(defconstant +pl011-int-rt+ #x040)
(defconstant +pl011-int-fe+ #x080)
(defconstant +pl011-int-pe+ #x100)
(defconstant +pl011-int-be+ #x200)
(defconstant +pl011-int-oe+ #x400)

;; Flag register bits ([PL011] 3.3.3)
(defconstant +fr-rxfe+ #x10)
(defconstant +fr-txff+ #x20)
(defconstant +fr-rxff+ #x40)
(defconstant +fr-txfe+ #x80)

(defstruct (pl011 (:include dev))
  ;; Declared register backing slots
  (rsr 0 :type u32)
  (ilpr 0 :type u32)
  (ibrd 0 :type u32)
  (fbrd 0 :type u32)
  (lcr-h 0 :type u32)
  (cr #x0300 :type u32)
  (ifls #x12 :type u32)
  (imsc 0 :type u32)
  (ris 0 :type u32)
  (dmacr 0 :type u32)
  ;; 16-entry RX FIFO (12-bit entries: data 7:0, FE/PE/BE/OE 11:8) and 16-byte TX FIFO
  (rx-buf (make-array 16 :element-type 'u16 :initial-element 0) :type (simple-array u16 (16)))
  (rx-head 0 :type u32)
  (rx-count 0 :type u32)
  (tx-buf (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  (tx-head 0 :type u32)
  (tx-count 0 :type u32)
  (chars-sent 0 :type u64))

(defun pl011-fifo-depth (u)
  "Effective FIFO depth: 16 when LCR_H.FEN (bit 4) is set, else 1 ([PL011] 3.3.7)."
  (declare (type pl011 u))
  (if (logbitp 4 (pl011-lcr-h u)) 16 1))

(defun pl011-rx-trigger (u)
  "RX FIFO interrupt trigger level from IFLS[5:3] ([PL011] 3.3.9)."
  (declare (type pl011 u))
  (if (not (logbitp 4 (pl011-lcr-h u)))
      1
      (case (ldb (byte 3 3) (pl011-ifls u))
        (0 2) (1 4) (2 8) (3 12) (4 14) (t 8))))

(defun pl011-tx-trigger (u)
  "TX FIFO interrupt trigger level from IFLS[2:0] ([PL011] 3.3.9)."
  (declare (type pl011 u))
  (if (not (logbitp 4 (pl011-lcr-h u)))
      0
      (case (ldb (byte 3 0) (pl011-ifls u))
        (0 2) (1 4) (2 8) (3 12) (4 14) (t 8))))

(defun pl011-update-irq (u)
  (declare (type pl011 u))
  (let ((ris (pl011-ris u)))
    (declare (type u32 ris))
    (if (>= (pl011-rx-count u) (pl011-rx-trigger u))
        (setq ris (logior ris +pl011-int-rx+))
        (setq ris (logand ris (logxor #x7FF +pl011-int-rx+))))
    ;; [PL011] 3.4: RTIS clears automatically once the RX FIFO is empty
    (when (= (pl011-rx-count u) 0)
      (setq ris (logand ris (logxor #x7FF +pl011-int-rt+))))
    (if (<= (pl011-tx-count u) (pl011-tx-trigger u))
        (setq ris (logior ris +pl011-int-tx+))
        (setq ris (logand ris (logxor #x7FF +pl011-int-tx+))))
    (setf (pl011-ris u) ris
          (dev-irq u) (if (/= (logand ris (pl011-imsc u)) 0) 1 0)))
  nil)

(defun pl011-rx-timeout (u)
  "Assert receive timeout interrupt (RTIS) when unread bytes remain in RX FIFO ([PL011] 3.4)."
  (declare (type pl011 u))
  (when (> (pl011-rx-count u) 0)
    (setf (pl011-ris u) (logior (pl011-ris u) +pl011-int-rt+))
    (pl011-update-irq u))
  nil)

(defun pl011-receive (u byte err-flags)
  "Push BYTE with optional 4-bit error mask ERR-FLAGS (FE=1, PE=2, BE=4, OE=8) into RX FIFO -> 1 on accept, 0 on overrun."
  (declare (type pl011 u) (type u32 byte err-flags))
  (let ((depth (pl011-fifo-depth u)))
    (declare (type u32 depth))
    (if (>= (pl011-rx-count u) depth)
        (progn
          (setf (pl011-rsr u) (logior (pl011-rsr u) #x08)
                (pl011-ris u) (logior (pl011-ris u) +pl011-int-oe+))
          (pl011-update-irq u)
          0)
        (let* ((tail (logand (+ (pl011-rx-head u) (pl011-rx-count u)) 15))
               (entry (logior (logand byte #xFF) (ash (logand err-flags #x0F) 8))))
          (declare (type u32 tail entry))
          (setf (aref (pl011-rx-buf u) tail) (wrap 16 entry)
                (pl011-rx-count u) (+ (pl011-rx-count u) 1)
                ;; [PL011] 3.4: raise RTIS so sub-threshold RX FIFO bytes still wake interrupt-driven drivers
                (pl011-ris u) (logior (pl011-ris u) +pl011-int-rt+))
          (when (logbitp 0 err-flags) (setf (pl011-ris u) (logior (pl011-ris u) +pl011-int-fe+)))
          (when (logbitp 1 err-flags) (setf (pl011-ris u) (logior (pl011-ris u) +pl011-int-pe+)))
          (when (logbitp 2 err-flags) (setf (pl011-ris u) (logior (pl011-ris u) +pl011-int-be+)))
          (when (logbitp 3 err-flags) (setf (pl011-ris u) (logior (pl011-ris u) +pl011-int-oe+)))
          (pl011-update-irq u)
          1))))

(defun pl011-take-tx (u)
  "Pop oldest byte from TX FIFO -> byte + 256, or 0 when empty."
  (declare (type pl011 u))
  (if (= (pl011-tx-count u) 0)
      0
      (let ((b (aref (pl011-tx-buf u) (pl011-tx-head u))))
        (declare (type u8 b))
        (setf (pl011-tx-head u) (logand (+ (pl011-tx-head u) 1) 15)
              (pl011-tx-count u) (- (pl011-tx-count u) 1))
        (pl011-update-irq u)
        (+ b 256))))

(defun pl011-dr-read (u)
  (declare (type pl011 u))
  (if (= (pl011-rx-count u) 0)
      0
      (let ((entry (aref (pl011-rx-buf u) (pl011-rx-head u))))
        (declare (type u32 entry))
        (setf (pl011-rx-head u) (logand (+ (pl011-rx-head u) 1) 15)
              (pl011-rx-count u) (- (pl011-rx-count u) 1)
              (pl011-rsr u) (ldb (byte 4 8) entry))
        (pl011-update-irq u)
        entry)))

(defun pl011-dr-write (u v)
  (declare (type pl011 u) (type u32 v))
  (let ((b (logand v #xFF)))
    (declare (type u32 b))
    (cond ((logbitp 7 (pl011-cr u))                         ; Loopback Enable (LBE)
           (pl011-receive u b 0))
          ((< (pl011-tx-count u) (pl011-fifo-depth u))
           (let ((tail (logand (+ (pl011-tx-head u) (pl011-tx-count u)) 15)))
             (declare (type u32 tail))
             (setf (aref (pl011-tx-buf u) tail) (wrap 8 b)
                   (pl011-tx-count u) (+ (pl011-tx-count u) 1)
                   (pl011-chars-sent u) (+ (pl011-chars-sent u) 1)))))
    (pl011-update-irq u))
  nil)

(defun pl011-fr-read (u)
  (declare (type pl011 u))
  (let ((depth (pl011-fifo-depth u)))
    (declare (type u32 depth))
    (logior (if (= (pl011-tx-count u) 0) +fr-txfe+ 0)
            (if (>= (pl011-rx-count u) depth) +fr-rxff+ 0)
            (if (>= (pl011-tx-count u) depth) +fr-txff+ 0)
            (if (= (pl011-rx-count u) 0) +fr-rxfe+ 0))))

(defun pl011-icr-write (u written)
  (declare (type pl011 u) (type u32 written))
  (setf (pl011-ris u) (logand (pl011-ris u) (logxor #x7FF (logand written #x7FF))))
  (pl011-update-irq u)
  nil)

(defun pl011-periph-id (idx)
  (declare (type u32 idx))
  (case idx (0 #x11) (1 #x10) (2 #x14) (t #x00)))

(defun pl011-pcell-id (idx)
  (declare (type u32 idx))
  (case idx (0 #x0D) (1 #xF0) (2 #x05) (t #xB1)))

(defdevice pl011 :size #x1000 :width 32 :order :le :lanes t :state (pl011 u :declared t) :rest 0)

(defdevreg pl011 dr        #x000 :keep 0 :read (pl011-dr-read u) :read-acts t :write ((pl011-dr-write u written)))
(defdevreg pl011 rsr       #x004 :keep 0 :slot t :write ((setf (pl011-rsr u) 0)))
(defdevreg pl011 fr        #x018 :access :ro :read (pl011-fr-read u))
(defdevreg pl011 ilpr      #x020 :keep #xFF)
(defdevreg pl011 ibrd      #x024 :keep #xFFFF)
(defdevreg pl011 fbrd      #x028 :keep #x3F)
(defdevreg pl011 lcr-h     #x02C :keep #xFF
  :write ((unless (logbitp 4 (pl011-lcr-h u))
            (when (> (pl011-rx-count u) 1) (setf (pl011-rx-count u) 1))
            (when (> (pl011-tx-count u) 1) (setf (pl011-tx-count u) 1)))
          (pl011-update-irq u)))
(defdevreg pl011 cr        #x030 :reset #x0300 :keep #xFFFF)
(defdevreg pl011 ifls      #x034 :reset #x12 :keep #x3F :write ((pl011-update-irq u)))
(defdevreg pl011 imsc      #x038 :keep #x7FF :write ((pl011-update-irq u)))
(defdevreg pl011 ris       #x03C :access :ro)
(defdevreg pl011 mis       #x040 :access :ro :read (logand (pl011-ris u) (pl011-imsc u)))
(defdevreg pl011 icr       #x044 :access :wo :keep 0 :write ((pl011-icr-write u written)))
(defdevreg pl011 dmacr     #x048 :keep #x07)
(defdevreg pl011 periph-id (#xFE0 :count 4 :stride 4) :access :ro :read (pl011-periph-id i))
(defdevreg pl011 pcell-id  (#xFF0 :count 4 :stride 4) :access :ro :read (pl011-pcell-id i))

(define-device-access pl011)

(defun pl011-reset (u)
  (declare (type pl011 u))
  (dev-reset u)
  (pl011-registers-reset u)
  (setf (pl011-rx-head u) 0 (pl011-rx-count u) 0
        (pl011-tx-head u) 0 (pl011-tx-count u) 0
        (pl011-chars-sent u) 0)
  (pl011-update-irq u)
  nil)
