;;;; z8530.lisp - Zilog Z8530 / Z85C30 SCC dual serial communications controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [Z8530] (Zilog Z8530 / Z85C30 SCC/ESCC User's Manual, UM0109):
;;;;   - Two independent full-duplex serial channels: Channel A (0) and Channel B (1).
;;;;   - Standard 4-port address decode (A/nB, D/nC):
;;;;       0  Channel B Control (WR0..WR15 / RR0..RR15 via register pointer)
;;;;       1  Channel B Data    (alias for WR8 / RR8)
;;;;       2  Channel A Control
;;;;       3  Channel A Data
;;;;     Custom board layouts (Sun, PowerMac, Atari) may call Z8530-CTRL-READ/WRITE
;;;;     and Z8530-DATA-READ/WRITE directly with +Z8530-CH-A+ / +Z8530-CH-B+.
;;;;   - Write registers WR0..WR15 (WR2 and WR9 are shared across channels):
;;;;       WR0  Register pointer (2:0), commands (5:3: Point High, Reset Ext/Status,
;;;;            Send Abort, Enable Int on Next Rx, Reset Tx Int Pending, Error Reset,
;;;;            Reset Highest IUS), CRC reset (7:6)
;;;;       WR1  Tx/Rx Interrupt and Wait/DMA mode control
;;;;       WR2  Interrupt Vector (shared)
;;;;       WR3  Receive parameters (Rx Enable bit 0, bits/char 7:6)
;;;;       WR4  Tx/Rx misc parameters (clock mode, stop bits, parity)
;;;;       WR5  Transmit parameters (Tx Enable bit 3, DTR 7, RTS 1, Break 4)
;;;;       WR8  Transmit Buffer (pushes to TX FIFO)
;;;;       WR9  Master Interrupt Control (VIS 0, NV 1, DLC 2, MIE 3, Status High 4,
;;;;            Reset bits 7:6: 1=ChB reset, 2=ChA reset, 3=Hardware reset)
;;;;       WR12/WR13  Baud Rate Generator Time Constant (low / high byte)
;;;;       WR14 Misc control (BRG Enable bit 0, Local Loopback bit 4, Auto Echo 3)
;;;;       WR15 External/Status Interrupt Control
;;;;   - Read registers RR0..RR15:
;;;;       RR0  Rx Char Avail (0), Zero Count (1), Tx Buf Empty (2), DCD (3),
;;;;            Sync/Hunt (4), CTS (5), Tx Underrun (6), Break/Abort (7)
;;;;       RR1  All Sent (0), Parity/Overrun/Framing errors (4..6)
;;;;       RR2  Interrupt Vector (ChA unmodified; ChB status-modified when VIS=1)
;;;;       RR3  Interrupt Pending bits (ChA only: A-Rx 5, A-Tx 4, A-Ext 3, B-Rx 2, B-Tx 1, B-Ext 0)
;;;;       RR8  Receive Buffer (pops from RX FIFO)
;;;;       RR12/RR13 Time Constant; RR15 Ext/Status IE.

(in-package :dev.io.z8530)

(defconstant +z8530-ch-a+ 0)
(defconstant +z8530-ch-b+ 1)
(defconstant +z8530-fifo-len+ 8)

;; RR3 interrupt pending bit masks (ChA 5:3, ChB 2:0; priority order: A-Rx > A-Tx > A-Ext > B-Rx > B-Tx > B-Ext)
(defconstant +ip-a-rx+ #x20)
(defconstant +ip-a-tx+ #x10)
(defconstant +ip-a-ext+ #x08)
(defconstant +ip-b-rx+ #x04)
(defconstant +ip-b-tx+ #x02)
(defconstant +ip-b-ext+ #x01)

(defmacro z8530-arr (type n init)
  `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (z8530 (:include dev))
  ;; Per-channel WR0..15 and RR0..15 (index = ch * 16 + reg)
  (wr (z8530-arr u8 32 0) :type (simple-array u8 (32)))
  (rr (z8530-arr u8 32 0) :type (simple-array u8 (32)))
  ;; Per-channel register pointer (0..15)
  (reg-ptr (z8530-arr u8 2 0) :type (simple-array u8 (2)))
  ;; Shared interrupt control (WR2 vector, WR9 master control) & pending/IUS bitmasks
  (int-vec 0 :type u8)
  (mic 0 :type u8)                          ; WR9
  (ip 0 :type u8)                           ; 6-bit pending mask (RR3)
  (ius 0 :type u8)                          ; 6-bit Interrupt Under Service mask
  ;; Per-channel 8-byte RX and TX FIFOs (index = ch * 8 + pos)
  (rx-buf (z8530-arr u8 16 0) :type (simple-array u8 (16)))
  (rx-head (z8530-arr u32 2 0) :type (simple-array u32 (2)))
  (rx-cnt (z8530-arr u32 2 0) :type (simple-array u32 (2)))
  (tx-buf (z8530-arr u8 16 0) :type (simple-array u8 (16)))
  (tx-head (z8530-arr u32 2 0) :type (simple-array u32 (2)))
  (tx-cnt (z8530-arr u32 2 0) :type (simple-array u32 (2)))
  ;; Per-channel modem input lines (CTS=0x20, DCD=0x08) and ext-status latch
  (modem (z8530-arr u8 2 #x28) :type (simple-array u8 (2)))
  (ext-latched (z8530-arr u8 2 0) :type (simple-array u8 (2)))
  (tx-ip (z8530-arr u8 2 0) :type (simple-array u8 (2)))
  (ext-ip (z8530-arr u8 2 0) :type (simple-array u8 (2))))

(defun z8530-wr-get (s ch reg)
  (declare (type z8530 s) (type u32 ch reg))
  (let ((c (logand ch 1)) (r (logand reg 15)))
    (declare (type u32 c r))
    (cond ((= r 2) (z8530-int-vec s))
          ((= r 9) (z8530-mic s))
          (t (aref (z8530-wr s) (+ (* c 16) r))))))

(defun z8530-wr-set (s ch reg v)
  (declare (type z8530 s) (type u32 ch reg v))
  (let ((c (logand ch 1)) (r (logand reg 15)) (b (logand v #xFF)))
    (declare (type u32 c r b))
    (setf (aref (z8530-wr s) (+ (* c 16) r)) b)
    (when (= r 2) (setf (z8530-int-vec s) b))
    (when (= r 9) (setf (z8530-mic s) b)))
  nil)

(defun z8530-baud-tc (s ch)
  "16-bit baud rate time constant (WR13:WR12) for channel CH."
  (declare (type z8530 s) (type u32 ch))
  (let ((c (logand ch 1)))
    (declare (type u32 c))
    (logior (aref (z8530-wr s) (+ (* c 16) 12))
            (ash (aref (z8530-wr s) (+ (* c 16) 13)) 8))))

(defun z8530-update-irq (s)
  "Recompute RR3 pending bits and DEV-IRQ from channel states and WR1/WR9."
  (declare (type z8530 s))
  (let ((ip 0))
    (declare (type u32 ip))
    (dotimes (c 2)
      (let* ((wr1 (aref (z8530-wr s) (+ (* c 16) 1)))
             (rx-mode (ldb (byte 2 3) wr1))
             (tx-en (logbitp 1 wr1))
             (ext-en (logbitp 0 wr1))
             (shift (if (= c 0) 3 0)))
        (declare (type u32 wr1 rx-mode shift))
        (when (and (/= rx-mode 0) (> (aref (z8530-rx-cnt s) c) 0))
          (setq ip (logior ip (ash 4 shift))))
        (when (and tx-en (/= (aref (z8530-tx-ip s) c) 0))
          (setq ip (logior ip (ash 2 shift))))
        (when (and ext-en (/= (aref (z8530-ext-ip s) c) 0))
          (setq ip (logior ip (ash 1 shift))))))
    (setf (z8530-ip s) (logand ip #x3F))
    ;; Raise IRQ when MIE (WR9 bit 3) is set and an unmasked higher-priority IP exceeds active IUS
    (let ((pending-hi (logand ip (logxor #x3F (z8530-ius s)))))
      (declare (type u32 pending-hi))
      (setf (dev-irq s) (if (and (logbitp 3 (z8530-mic s)) (/= pending-hi 0)) 1 0))))
  nil)

(defun z8530-highest-bit (mask)
  "Highest set bit index (5..0) in 6-bit MASK, or 6 when zero."
  (declare (type u32 mask))
  (cond ((logbitp 5 mask) 5)
        ((logbitp 4 mask) 4)
        ((logbitp 3 mask) 3)
        ((logbitp 2 mask) 2)
        ((logbitp 1 mask) 1)
        ((logbitp 0 mask) 0)
        (t 6)))

(defun z8530-status-code (s)
  "3-bit interrupt status code for RR2B / IACK ([Z8530] Table 5-2)."
  (declare (type z8530 s))
  (let ((bit (z8530-highest-bit (logand (z8530-ip s) (logxor #x3F (z8530-ius s))))))
    (declare (type u32 bit))
    (case bit
      (5 #x06)                                              ; ChA Rx Char Avail
      (4 #x04)                                              ; ChA Tx Buffer Empty
      (3 #x05)                                              ; ChA Ext/Status
      (2 #x02)                                              ; ChB Rx Char Avail
      (1 #x00)                                              ; ChB Tx Buffer Empty
      (0 #x01)                                              ; ChB Ext/Status
      (t #x03))))                                           ; No interrupt pending (Special/Idle)

(defun z8530-modified-vec (s)
  "Apply WR9.VIS / Status High-Low encoding to WR2 ([Z8530] 5.1.10)."
  (declare (type z8530 s))
  (let ((vec (z8530-int-vec s)) (mic (z8530-mic s)))
    (declare (type u32 vec mic))
    (if (not (logbitp 0 mic))                               ; VIS=0: unmodified
        vec
        (let ((code (z8530-status-code s)))
          (declare (type u32 code))
          (if (logbitp 4 mic)                               ; Status High (bits 6:4 reversed)
              (let ((rev (logior (ash (logand code 1) 2) (logand code 2) (ldb (byte 1 2) code))))
                (declare (type u32 rev))
                (logior (logand vec #x8F) (ash rev 4)))
              ;; Status Low (bits 3:1)
              (logior (logand vec #xF1) (ash code 1)))))))

(defun z8530-iack (s)
  "Acknowledge highest pending interrupt: latch its IUS bit and return the vector."
  (declare (type z8530 s))
  (let* ((vec (z8530-modified-vec s))
         (bit (z8530-highest-bit (logand (z8530-ip s) (logxor #x3F (z8530-ius s))))))
    (declare (type u32 vec bit))
    (when (< bit 6)
      (setf (z8530-ius s) (logior (z8530-ius s) (ash 1 bit)))
      (z8530-update-irq s))
    vec))

(defun z8530-reset-channel (s ch)
  (declare (type z8530 s) (type u32 ch))
  (let ((c (logand ch 1)))
    (declare (type u32 c))
    (dotimes (r 16)
      (unless (or (= r 2) (= r 9))
        (setf (aref (z8530-wr s) (+ (* c 16) r)) 0
              (aref (z8530-rr s) (+ (* c 16) r)) 0)))
    (setf (aref (z8530-wr s) (+ (* c 16) 15)) #xF8          ; WR15 default: all ext enables except zero-count
          (aref (z8530-rr s) (+ (* c 16) 0)) (logior #x44 (aref (z8530-modem s) c)) ; Tx Empty + Tx Underrun
          (aref (z8530-rr s) (+ (* c 16) 1)) #x01           ; All Sent
          (aref (z8530-reg-ptr s) c) 0
          (aref (z8530-rx-head s) c) 0 (aref (z8530-rx-cnt s) c) 0
          (aref (z8530-tx-head s) c) 0 (aref (z8530-tx-cnt s) c) 0
          (aref (z8530-ext-latched s) c) 0
          (aref (z8530-tx-ip s) c) 0
          (aref (z8530-ext-ip s) c) 0)
    ;; Clear channel's IUS bits
    (let ((cmask (if (= c 0) #x38 #x07)))
      (declare (type u32 cmask))
      (setf (z8530-ius s) (logand (z8530-ius s) (logxor #x3F cmask))))
    (z8530-update-irq s))
  nil)

(defun z8530-receive (s ch b)
  "Deliver incoming byte B to channel CH (0=A, 1=B) RX FIFO -> 1 on accept, 0 on overrun."
  (declare (type z8530 s) (type u32 ch b))
  (let ((c (logand ch 1)))
    (declare (type u32 c))
    (if (>= (aref (z8530-rx-cnt s) c) +z8530-fifo-len+)
        (progn
          (setf (aref (z8530-rr s) (+ (* c 16) 1)) (logior (aref (z8530-rr s) (+ (* c 16) 1)) #x20)) ; Rx Overrun
          0)
        (let ((tail (logand (+ (aref (z8530-rx-head s) c) (aref (z8530-rx-cnt s) c)) 7)))
          (declare (type u32 tail))
          (setf (aref (z8530-rx-buf s) (+ (* c 8) tail)) (logand b #xFF)
                (aref (z8530-rx-cnt s) c) (+ (aref (z8530-rx-cnt s) c) 1)
                (aref (z8530-rr s) (+ (* c 16) 0)) (logior (aref (z8530-rr s) (+ (* c 16) 0)) #x01))
          (z8530-update-irq s)
          1))))

(defun z8530-take-tx (s ch)
  "Pop oldest transmitted byte from channel CH TX FIFO -> byte + 256, or 0 when empty."
  (declare (type z8530 s) (type u32 ch))
  (let ((c (logand ch 1)))
    (declare (type u32 c))
    (if (= (aref (z8530-tx-cnt s) c) 0)
        0
        (let ((b (aref (z8530-tx-buf s) (+ (* c 8) (aref (z8530-tx-head s) c)))))
          (declare (type u8 b))
          (setf (aref (z8530-tx-head s) c) (logand (+ (aref (z8530-tx-head s) c) 1) 7)
                (aref (z8530-tx-cnt s) c) (- (aref (z8530-tx-cnt s) c) 1))
          (when (= (aref (z8530-tx-cnt s) c) 0)
            (setf (aref (z8530-rr s) (+ (* c 16) 0)) (logior (aref (z8530-rr s) (+ (* c 16) 0)) #x04)
                  (aref (z8530-rr s) (+ (* c 16) 1)) (logior (aref (z8530-rr s) (+ (* c 16) 1)) #x01)
                  (aref (z8530-tx-ip s) c) 1))
          (z8530-update-irq s)
          (+ b 256)))))

(defun z8530-set-modem (s ch cts dcd)
  "Update CTS (bit 5) and DCD (bit 3) modem lines for channel CH."
  (declare (type z8530 s) (type u32 ch cts dcd))
  (let* ((c (logand ch 1))
         (new (logior (if (/= cts 0) #x20 0) (if (/= dcd 0) #x08 0)))
         (old (aref (z8530-modem s) c))
         (diff (logxor new old)))
    (declare (type u32 c new old diff))
    (setf (aref (z8530-modem s) c) new)
    (when (= (aref (z8530-ext-latched s) c) 0)
      (setf (aref (z8530-rr s) (+ (* c 16) 0))
            (logior (logand (aref (z8530-rr s) (+ (* c 16) 0)) #xD7) new)))
    (when (/= (logand diff (aref (z8530-wr s) (+ (* c 16) 15))) 0)
      (setf (aref (z8530-ext-latched s) c) 1
            (aref (z8530-ext-ip s) c) 1)
      (z8530-update-irq s)))
  nil)

(defun z8530-data-read (s ch)
  (declare (type z8530 s) (type u32 ch))
  (let ((c (logand ch 1)))
    (declare (type u32 c))
    (if (= (aref (z8530-rx-cnt s) c) 0)
        0
        (let ((b (aref (z8530-rx-buf s) (+ (* c 8) (aref (z8530-rx-head s) c)))))
          (declare (type u8 b))
          (setf (aref (z8530-rx-head s) c) (logand (+ (aref (z8530-rx-head s) c) 1) 7)
                (aref (z8530-rx-cnt s) c) (- (aref (z8530-rx-cnt s) c) 1))
          (when (= (aref (z8530-rx-cnt s) c) 0)
            (setf (aref (z8530-rr s) (+ (* c 16) 0)) (logand (aref (z8530-rr s) (+ (* c 16) 0)) #xFE)))
          (z8530-update-irq s)
          b))))

(defun z8530-data-write (s ch v)
  (declare (type z8530 s) (type u32 ch v))
  (let ((c (logand ch 1)) (b (logand v #xFF)))
    (declare (type u32 c b))
    (setf (aref (z8530-tx-ip s) c) 0)
    (cond ((logbitp 4 (aref (z8530-wr s) (+ (* c 16) 14)))  ; Local Loopback (WR14 bit 4)
           (z8530-receive s c b)
           (setf (aref (z8530-tx-ip s) c) 1))
          ((< (aref (z8530-tx-cnt s) c) +z8530-fifo-len+)
           (let ((tail (logand (+ (aref (z8530-tx-head s) c) (aref (z8530-tx-cnt s) c)) 7)))
             (declare (type u32 tail))
             (setf (aref (z8530-tx-buf s) (+ (* c 8) tail)) b
                   (aref (z8530-tx-cnt s) c) (+ (aref (z8530-tx-cnt s) c) 1))
             (when (>= (aref (z8530-tx-cnt s) c) +z8530-fifo-len+)
               (setf (aref (z8530-rr s) (+ (* c 16) 0)) (logand (aref (z8530-rr s) (+ (* c 16) 0)) #xFB)))
             (setf (aref (z8530-tx-ip s) c) 1))))
    (z8530-update-irq s))
  nil)

(defun z8530-rr-get (s ch reg)
  (declare (type z8530 s) (type u32 ch reg))
  (let ((c (logand ch 1)) (r (logand reg 15)))
    (declare (type u32 c r))
    (case r
      (0 (aref (z8530-rr s) (+ (* c 16) 0)))
      (1 (aref (z8530-rr s) (+ (* c 16) 1)))
      (2 (if (= c 0) (z8530-int-vec s) (z8530-modified-vec s)))
      (3 (if (= c 0) (z8530-ip s) 0))
      (8 (z8530-data-read s c))
      (10 (aref (z8530-rr s) (+ (* c 16) 10)))
      (12 (aref (z8530-wr s) (+ (* c 16) 12)))
      (13 (aref (z8530-wr s) (+ (* c 16) 13)))
      (15 (aref (z8530-wr s) (+ (* c 16) 15)))
      (t (aref (z8530-rr s) (+ (* c 16) r))))))

(defun z8530-ctrl-read (s ch)
  (declare (type z8530 s) (type u32 ch))
  (let* ((c (logand ch 1)) (reg (aref (z8530-reg-ptr s) c)))
    (declare (type u32 c reg))
    (setf (aref (z8530-reg-ptr s) c) 0)
    (z8530-rr-get s c reg)))

(defun z8530-ctrl-write (s ch v)
  (declare (type z8530 s) (type u32 ch v))
  (let* ((c (logand ch 1)) (reg (aref (z8530-reg-ptr s) c)) (b (logand v #xFF)))
    (declare (type u32 c reg b))
    (setf (aref (z8530-reg-ptr s) c) 0)
    (cond ((= reg 0)
           (let ((ptr (logand b 7)) (cmd (ldb (byte 3 3) b)))
             (declare (type u32 ptr cmd))
             (setf (aref (z8530-wr s) (+ (* c 16) 0)) b)
             (case cmd
               (1 (setq ptr (logior ptr 8)))                ; Point High (WR8..15 / RR8..15)
               (2 (setf (aref (z8530-ext-latched s) c) 0    ; Reset Ext/Status Interrupts
                        (aref (z8530-ext-ip s) c) 0
                        (aref (z8530-rr s) (+ (* c 16) 0))
                        (logior (logand (aref (z8530-rr s) (+ (* c 16) 0)) #xD7) (aref (z8530-modem s) c))))
               (5 (setf (aref (z8530-tx-ip s) c) 0))        ; Reset Tx Int Pending
               (6 (setf (aref (z8530-rr s) (+ (* c 16) 1))  ; Error Reset
                        (logand (aref (z8530-rr s) (+ (* c 16) 1)) #x8F)))
               (7 (let ((hi (z8530-highest-bit (z8530-ius s)))) ; Reset Highest IUS
                    (declare (type u32 hi))
                    (when (< hi 6)
                      (setf (z8530-ius s) (logand (z8530-ius s) (logxor #x3F (ash 1 hi)))))))
               (t nil))
             (setf (aref (z8530-reg-ptr s) c) ptr)
             (z8530-update-irq s)))
          ((= reg 8) (z8530-data-write s c b))
          ((= reg 9)
           (z8530-wr-set s c 9 b)
           (let ((rst (ldb (byte 2 6) b)))
             (declare (type u32 rst))
             (case rst
               (1 (z8530-reset-channel s +z8530-ch-b+))
               (2 (z8530-reset-channel s +z8530-ch-a+))
               (3 (z8530-reset s))
               (t (z8530-update-irq s)))))
          (t
           (z8530-wr-set s c reg b)
           (z8530-update-irq s))))
  nil)

(defdevice z8530 :size 4 :width 8 :state (z8530 s :declared t) :rest 0)
(defdevreg z8530 ctrl-b 0 :keep 0 :read (z8530-ctrl-read s +z8530-ch-b+) :read-acts t
  :write ((z8530-ctrl-write s +z8530-ch-b+ v)))
(defdevreg z8530 data-b 1 :keep 0 :read (z8530-data-read s +z8530-ch-b+) :read-acts t
  :write ((z8530-data-write s +z8530-ch-b+ v)))
(defdevreg z8530 ctrl-a 2 :keep 0 :read (z8530-ctrl-read s +z8530-ch-a+) :read-acts t
  :write ((z8530-ctrl-write s +z8530-ch-a+ v)))
(defdevreg z8530 data-a 3 :keep 0 :read (z8530-data-read s +z8530-ch-a+) :read-acts t
  :write ((z8530-data-write s +z8530-ch-a+ v)))

(define-device-access z8530)

(defun z8530-reset (s)
  (declare (type z8530 s))
  (dev-reset s)
  (setf (z8530-int-vec s) 0 (z8530-mic s) 0 (z8530-ip s) 0 (z8530-ius s) 0)
  (z8530-reset-channel s +z8530-ch-a+)
  (z8530-reset-channel s +z8530-ch-b+)
  nil)
