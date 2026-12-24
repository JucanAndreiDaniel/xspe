;;;; apbdma.lisp - Tegra's APB DMA: 32 channels that move bytes between memory and an APB device's FIFO.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The registers as [T210TRM] 21.2.5 and 21.2.6 give them (byte offset,
;;;; reset value). The global ones:
;;;;
;;;;   000h COMMAND (0): GEN (31), the controller on; off, no channel moves
;;;;   004h STATUS (read): BSY_n, the channels with a transfer active
;;;;   014h IRQ_STA_CPU (read): the channels' interrupts to the CPU after
;;;;        the mask; 018h IRQ_STA_COP the same to the COP
;;;;   01Ch IRQ_MASK (read): the mask; 020h IRQ_MASK_SET and 024h
;;;;        IRQ_MASK_CLR set and clear its bits ([LINUXAPBDMA] writes 01Ch
;;;;        and 020h); the TRM gives no reset value: 0 here
;;;;
;;;; Channel n's at 1000h + 40h n:
;;;;
;;;;   00h CSR (0): ENB (31), IE_EOC (30), HOLD (29), DIR (28: 1 memory to
;;;;       the device), ONCE (27), FLOW (21), REQ_SEL (20:16: the device
;;;;       whose request paces the bursts)
;;;;   04h STA: BSY (31), ISE_EOC (30, write 1 to clear), PING_PONG_STA
;;;;       (28), DMA_ACTIVITY (27: a burst in progress; always 0 here, the
;;;;       model moves a burst at once: Horizon's Bus sysmodule pauses its RX
;;;;       channel and waits for it to clear), CHANNEL_PAUSE (26)
;;;;   08h DMA_BYTE_STA (read): the bytes moved
;;;;   0Ch CSRE (0): CHANNEL_PAUSE (31)
;;;;   10h AHB_PTR (0): the memory address (a device address: the board
;;;;       translates it, the MC's client PPCS)
;;;;   14h AHB_SEQ (26000000h): INTR_ENB (31: 1 to the CPU, 0 to the COP),
;;;;       AHB_BUS_WIDTH (30:28), AHB_DATA_SWAP (27), AHB_BURST (26:24),
;;;;       DBL_BUF (19), WRAP (18:16)
;;;;   18h APB_PTR (0): the device's register
;;;;   1Ch APB_SEQ (20010000h): APB_BUS_WIDTH (30:28: 0 a byte, 2 a word),
;;;;       APB_DATA_SWAP (27), APB_ADDR_WRAP (18:16: 1 the one register)
;;;;   20h WCOUNT (0): bits 29:2, the block's length in bytes less 4
;;;;       ([LINUXAPBDMA] tegra_dma_prep_wcount: (len - 4) & FFFCh)
;;;;   24h WORD_TRANSFER (read): the count of 29:2 as [LINUXAPBDMA]'s
;;;;       get_current_xferred_count reads it: the block's length less 4
;;;;       less the bytes moved *(unverified: the TRM says only "APB-Current
;;;;       32-bit Word Cycles")*
;;;;
;;;; The model keeps the registers and a channel's progress; the board moves
;;;; the bytes (it reaches memory and the APB devices): TAPB-ACTIVE says which
;;;; channels may move, TAPB-MOVED counts what one moved. A block ends when
;;;; its length is moved: ISE_EOC is set, and in ONCE mode ENB is cleared;
;;;; otherwise the block starts again at AHB_PTR and PING_PONG_STA flips
;;;; *(unverified: when the hardware flips it)*.
;;;; Channel n's interrupt is bit n of the device's line word: ISE_EOC with
;;;; IE_EOC, INTR_ENB and the mask (the board wires bit n to SPI 104 + n,
;;;; [FREEBSDDT]). CSR.HOLD (bit 29) holds AHB_PTR without advancing
;;;; (UNVERIFIED, T210 TRM 21.2.6.1). Not modelled, each refused once: a wrap
;;;; of the memory address, a swap of the bytes, the trigger (CSRE's TRIG_SEL).

(in-package :dev.soc.tegra)

(defconstant +tapb-channels+ 32)

(defstruct (tegra-apbdma (:include dev) (:conc-name tapb-))
  (done (make-array +tapb-channels+ :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))     ; the bytes of the block moved
  (busy 0 :type (unsigned-byte 32))                   ; the channels with a block in progress
  (eoc 0 :type (unsigned-byte 32))                    ; ISE_EOC, a bit each
  (pong 0 :type (unsigned-byte 32))                   ; PING_PONG_STA, a bit each
  (mask 0 :type (unsigned-byte 32))                   ; IRQ_MASK
  (blocks 0 :type (unsigned-byte 64)))                ; blocks ended, for the logs

(defmacro tapb-r (d off) `(dev-reg ,d ,off))
(defmacro tapb-ch (ch off) `(+ #x1000 (* ,ch #x40) ,off))

(defun tapb-irq-bits (d intr-enb)
  "the interrupt word for CPU (INTR-ENB 1) or COP (INTR-ENB 0): EOC with IE_EOC, matching INTR_ENB, and IRQ_MASK"
  (declare (type tegra-apbdma d) (type u32 intr-enb))
  (let ((v 0))
    (declare (type u32 v))
    (when (/= (tapb-eoc d) 0)
      (dotimes (ch +tapb-channels+)
        (when (and (logbitp ch (tapb-eoc d)) (logbitp 30 (tapb-r d (tapb-ch ch 0)))
                   (= (ldb (byte 1 31) (tapb-r d (tapb-ch ch #x14))) intr-enb))
          (setq v (logior v (ash 1 ch))))))
    (logand v (tapb-mask d))))

(defun tapb-line (d)
  "the line word: channel n's CPU interrupt in bit n"
  (declare (type tegra-apbdma d))
  (setf (dev-irq d) (tapb-irq-bits d 1))
  nil)

(defun tapb-len (d ch)
  "channel CH's block length in bytes"
  (declare (type tegra-apbdma d) (type u32 ch))
  (+ (logand (tapb-r d (tapb-ch ch #x20)) #x3FFFFFFC) 4))

(defun tapb-active (d)
  "the channels that may move bytes now: busy, not paused, the controller on"
  (declare (type tegra-apbdma d))
  (if (or (= (tapb-busy d) 0) (not (logbitp 31 (tapb-r d 0))))
      0
      (let ((v (tapb-busy d)))
        (declare (type u32 v))
        (dotimes (ch +tapb-channels+)
          (when (and (logbitp ch v) (logbitp 31 (tapb-r d (tapb-ch ch #x0C))))
            (setq v (logand v (wrap 32 (lognot (ash 1 ch)))))))
        v)))

(defun tapb-to-device-p (d ch) (declare (type tegra-apbdma d) (type u32 ch)) (logbitp 28 (tapb-r d (tapb-ch ch 0))))
(defun tapb-flow-p (d ch) (declare (type tegra-apbdma d) (type u32 ch)) (logbitp 21 (tapb-r d (tapb-ch ch 0))))
(defun tapb-req (d ch) (declare (type tegra-apbdma d) (type u32 ch)) (ldb (byte 5 16) (tapb-r d (tapb-ch ch 0))))
(defun tapb-apb (d ch) (declare (type tegra-apbdma d) (type u32 ch)) (logand (tapb-r d (tapb-ch ch #x18)) #xFFFFFFFC))

(defun tapb-unit (d ch)
  "the bytes of one APB access: 1, 2 or 4"
  (declare (type tegra-apbdma d) (type u32 ch))
  (let ((w (ldb (byte 3 28) (tapb-r d (tapb-ch ch #x1C)))))
    (if (= w 0) 1 (if (= w 1) 2 4))))

(defun tapb-ahb (d ch)
  "the memory (device) address of channel CH's next byte (held at AHB_PTR when CSR.HOLD bit 29 is set,
   otherwise wrapping within 2^(AHB_ADDR_WRAP+6) bytes when AHB_SEQ[18:16] != 0; TRM 21.4.2, UNVERIFIED)"
  (declare (type tegra-apbdma d) (type u32 ch))
  (let ((base (logand (tapb-r d (tapb-ch ch #x10)) #xFFFFFFFC)))
    (declare (type u32 base))
    (if (logbitp 29 (tapb-r d (tapb-ch ch 0)))
        base
        (let ((done (aref (tapb-done d) ch))
              (w (ldb (byte 3 16) (tapb-r d (tapb-ch ch #x14)))))
          (declare (type u32 done w))
          (if (= w 0)
              (wrap 32 (+ base done))
              (let ((mask (wrap 32 (- (ash 1 (+ w 6)) 1))))
                (declare (type u32 mask))
                (logior (logand base (wrap 32 (lognot mask)))
                        (logand (wrap 32 (+ base done)) mask))))))))

(defun tapb-swap32 (d ch w)
  "byte-swap 32-bit word W when channel CH has AHB_SEQ.AHB_DATA_SWAP (bit 27) XOR APB_SEQ.APB_DATA_SWAP (bit 27)
   enabled (UNVERIFIED byte-swap semantics)"
  (declare (type tegra-apbdma d) (type u32 ch w))
  (let ((ahb (logbitp 27 (tapb-r d (tapb-ch ch #x14))))
        (apb (logbitp 27 (tapb-r d (tapb-ch ch #x1C)))))
    (if (not (eq ahb apb))
        (logior (ash (ldb (byte 8 0) w) 24)
                (ash (ldb (byte 8 8) w) 16)
                (ash (ldb (byte 8 16) w) 8)
                (ldb (byte 8 24) w))
        w)))

(defun tapb-left (d ch)
  (declare (type tegra-apbdma d) (type u32 ch))
  (- (tapb-len d ch) (aref (tapb-done d) ch)))

(defun tapb-moved (d ch n)
  "N more bytes of channel CH's block moved; at its end ISE_EOC, and ENB cleared in ONCE mode"
  (declare (type tegra-apbdma d) (type u32 ch n))
  (setf (aref (tapb-done d) ch) (+ (aref (tapb-done d) ch) n))
  (when (>= (aref (tapb-done d) ch) (tapb-len d ch))
    (setf (tapb-eoc d) (logior (tapb-eoc d) (ash 1 ch)) (tapb-blocks d) (+ (tapb-blocks d) 1))
    (say 3 "tegra apbdma: channel " (udec ch) " moved its block of " (udec (tapb-len d ch)) " bytes")
    (if (logbitp 27 (tapb-r d (tapb-ch ch 0)))
        (setf (tapb-r d (tapb-ch ch 0)) (logand (tapb-r d (tapb-ch ch 0)) #x7FFFFFFF)
              (tapb-busy d) (logand (tapb-busy d) (wrap 32 (lognot (ash 1 ch)))))
        (setf (aref (tapb-done d) ch) 0 (tapb-pong d) (logxor (tapb-pong d) (ash 1 ch))))
    (tapb-line d))
  nil)

;;; ---- the registers -----------------------------------------------------------------------

(defun tapb-csr-written (d ch old csr)
  "CSR written: ENB rising starts the block, clear stops the channel"
  (declare (type tegra-apbdma d) (type u32 ch old csr))
  (cond ((and (not (logbitp 31 old)) (logbitp 31 csr))
         (setf (aref (tapb-done d) ch) 0 (tapb-busy d) (logior (tapb-busy d) (ash 1 ch)))
         (when (/= (ldb (byte 6 14) (tapb-r d (tapb-ch ch #x0C))) 0)
           (dev-refuse d 3 "tegra apbdma: CSRE's TRIG_SEL is not modelled: no trigger waited on"))
         (say 3 "tegra apbdma: channel " (udec ch) " on: DIR " (udec (ldb (byte 1 28) csr))
              ", APB " (hex (tapb-r d (tapb-ch ch #x18)) 8) ", " (udec (tapb-len d ch))
              " bytes, request " (udec (ldb (byte 5 16) csr))))
        ((not (logbitp 31 csr))
         (setf (tapb-busy d) (logand (tapb-busy d) (wrap 32 (lognot (ash 1 ch)))))))
  (tapb-line d))

;; what is only kept lies in DEV's words (DEV-REG); channel I's registers are at 1000h + 40h I
(defdevice tapb :size #x2000 :width 32 :lanes t :state (tegra-apbdma d :declared t)
  :rest (if (< off #x1800) (dev-read d off) 0)
  :rest-write ((cond ((< off #x1000) (dev-store d off v mask))
                     ((< off #x1800) (dev-store d off v mask) (tapb-line d)))))

(defdevreg tapb command      #x00 :place (dev-reg d 0))
(defdevreg tapb status       #x04 :access :ro :read (tapb-busy d))
(defdevreg tapb irq-sta-cpu  #x14 :access :ro :read (dev-irq d))
(defdevreg tapb irq-sta-cop  #x18 :access :ro :read (tapb-irq-bits d 0))
(defdevreg tapb irq-mask     #x1C :access :ro :read (tapb-mask d))
(defdevreg tapb irq-mask-set #x20 :keep 0 :read 0
  :write ((setf (tapb-mask d) (logior (tapb-mask d) v)) (tapb-line d)))
(defdevreg tapb irq-mask-clr #x24 :keep 0 :read 0
  :write ((setf (tapb-mask d) (logand (tapb-mask d) (wrap 32 (lognot v)))) (tapb-line d)))
(defdevreg tapb chan-wt      (#x44 :count 4) :place (dev-reg d (+ #x44 (* 4 i))) :reset #x11111111)

(defdevreg tapb csr      (#x1000 :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x00))
  :write ((tapb-csr-written d i old v)))
(defdevreg tapb sta      (#x1004 :count 32 :stride #x40) :keep 0
  :read (logior (ash (ldb (byte 1 i) (tapb-busy d)) 31) (ash (ldb (byte 1 i) (tapb-eoc d)) 30)
                (ash (ldb (byte 1 i) (tapb-pong d)) 28) (ash (ldb (byte 1 31) (tapb-r d (tapb-ch i #x0C))) 26))
  :write ((when (logbitp 30 v)                       ; ISE_EOC: write 1 to clear
            (setf (tapb-eoc d) (logand (tapb-eoc d) (wrap 32 (lognot (ash 1 i)))))
            (tapb-line d))))
(defdevreg tapb byte-sta (#x1008 :count 32 :stride #x40) :access :ro :read (aref (tapb-done d) i))
(defdevreg tapb csre     (#x100C :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x0C)) :write ((tapb-line d)))
(defdevreg tapb ahb-ptr  (#x1010 :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x10)) :write ((tapb-line d)))
(defdevreg tapb ahb-seq  (#x1014 :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x14)) :reset #x26000000
  :write ((tapb-line d)))
(defdevreg tapb apb-ptr  (#x1018 :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x18)) :write ((tapb-line d)))
(defdevreg tapb apb-seq  (#x101C :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x1C)) :reset #x20010000
  :write ((tapb-line d)))
(defdevreg tapb wcount   (#x1020 :count 32 :stride #x40) :place (dev-reg d (tapb-ch i #x20)) :write ((tapb-line d)))
(defdevreg tapb word-transfer (#x1024 :count 32 :stride #x40) :access :ro
  :read (let ((left (tapb-left d i)))
          (if (<= left 4) 0 (logand (- left 4) #x3FFFFFFC))))

(define-device-access tapb :read tapb-read :write tapb-write)

(defun tapb-reset (d)
  "the controller at its reset values ([T210TRM] 21.2.5, 21.2.6; CHAN_WT_REG0..3 per alula/tegra_slopemu apb_dma.h, UNVERIFIED), no channel busy"
  (declare (type tegra-apbdma d))
  (dev-reset d)
  (tapb-registers-reset d)
  (dotimes (ch +tapb-channels+) (setf (aref (tapb-done d) ch) 0))
  (setf (tapb-busy d) 0 (tapb-eoc d) 0 (tapb-pong d) 0 (tapb-mask d) 0 (tapb-blocks d) 0 (dev-irq d) 0)
  nil)
