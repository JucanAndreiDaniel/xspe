;;;; sys.lisp - CDC 12-bit system mode: 160-A buffer channel & interrupts, PP 24-channel R/W/F/A/D interface, and exchange jump trigger.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [CDC160ARM] ch. II-III: CDC 160-A storage banks (r/d/i/b), buffer channel
;;;;     (BER/BXR, BLS, CBC, ATE, ATX, IBI, IBO), and 4-line interrupt system
;;;;     (vectors 0010, 0020, 0030, 0040 in bank 0; lockout cleared by CIL).
;;;;   - [C6000HR], [C170HR] 4-67, 4-72..4-75: CDC 6000 / Cyber 170 Peripheral
;;;;     Processor 12/24 I/O channels (Active/Full/Function/Data/Disconnect),
;;;;     Exchange Jump triggers (EXN 260x, MXN 261x, MAN 262x, RPN 27), and
;;;;     deadstart sequence; cross-checked against [DTCYBER] pp.c/channel.c
;;;;     *(unverified for exact 160-A buffer completion timing and channel status bits)*.

(in-package :isa.cdc12)

;;; ---- Helper to access 12-bit words in CDC12 private memory -----------------

(defun cdc12-mem-rd (cpu bank addr)
  "Read 12-bit word from BANK (0..7) at 12-bit word address ADDR."
  (declare (type cdc12 cpu) (type (unsigned-byte 8) bank) (type (unsigned-byte 16) addr))
  (let* ((wa (logior (ash (logand bank 7) 12) (logand addr #o7777)))
         (bi (* 2 wa))
         (m (cdc12-m cpu)))
    (declare (type (unsigned-byte 32) wa bi))
    (the (unsigned-byte 16)
         (logand (logior (ash (aref m bi) 8) (aref m (+ bi 1))) #o7777))))

(defun cdc12-mem-wr (cpu bank addr val)
  "Write 12-bit word VAL to BANK (0..7) at 12-bit word address ADDR."
  (declare (type cdc12 cpu) (type (unsigned-byte 8) bank)
           (type (unsigned-byte 16) addr val))
  (let* ((wa (logior (ash (logand bank 7) 12) (logand addr #o7777)))
         (bi (* 2 wa))
         (v (logand val #o7777))
         (m (cdc12-m cpu)))
    (declare (type (unsigned-byte 32) wa bi) (type (unsigned-byte 16) v))
    (setf (aref m bi) (logand (ash v -8) #xFF)
          (aref m (+ bi 1)) (logand v #xFF)))
  nil)

;;; ---- CDC 160-A Buffer Channel ([CDC160ARM] ch. III) ------------------------

(defun cdc12-buf-clear (cpu)
  "Clear 160-A buffer channel controls (CBC, 01 04)."
  (declare (type cdc12 cpu))
  (setf (cdc12-buf-active cpu) +buf-idle+
        (cdc12-buf-ready cpu) 0)
  nil)

(defun cdc12-buf-start (cpu dir term-addr)
  "Initiate 160-A buffer input (DIR=1, IBI) or output (DIR=2, IBO) up to BXR=TERM-ADDR."
  (declare (type cdc12 cpu) (type (unsigned-byte 8) dir) (type (unsigned-byte 16) term-addr))
  (setf (cdc12-bxr cpu) (logand term-addr #o7777)
        (cdc12-buf-active cpu) dir)
  nil)

(defun cdc12-block-store (cpu term-addr)
  "160-A BLS (01 00 m): fill buffer bank from BER up to TERM-ADDR with (A), updating BER."
  (declare (type cdc12 cpu) (type (unsigned-byte 16) term-addr))
  (let ((b (aref (cdc12-bank cpu) +bank-b+))
        (a (logand (cdc12-ber cpu) #o7777))
        (end (logand term-addr #o7777))
        (val (logand (aref (cdc12-r cpu) +ra+) #o7777))
        (limit 0))
    (declare (type (unsigned-byte 8) b)
             (type (unsigned-byte 16) a end val limit))
    (loop
      (when (or (= a end) (>= limit 4096)) (return))
      (cdc12-mem-wr cpu b a val)
      (setq a (logand (+ a 1) #o7777)
            limit (+ limit 1)))
    (setf (cdc12-ber cpu) a))
  nil)

(defun cdc12-buf-dev-put (cpu word)
  "Supply one 12-bit input word WORD from buffer-channel device."
  (declare (type cdc12 cpu) (type (unsigned-byte 16) word))
  (setf (cdc12-buf-data cpu) (logand word #o7777)
        (cdc12-buf-ready cpu) 1)
  nil)

(defun cdc12-buf-dev-get (cpu)
  "Read last 12-bit output word sent by buffer channel and mark device ready for next word."
  (declare (type cdc12 cpu))
  (let ((w (cdc12-buf-data cpu)))
    (setf (cdc12-buf-ready cpu) 0)
    (the (unsigned-byte 16) w)))

(defun cdc12-buf-step (cpu)
  "Advance active 160-A buffer channel by one word; latches line-0 interrupt on completion."
  (declare (type cdc12 cpu))
  (let ((act (cdc12-buf-active cpu)))
    (when (/= act +buf-idle+)
      (let ((ber (logand (cdc12-ber cpu) #o7777))
            (bxr (logand (cdc12-bxr cpu) #o7777))
            (b (aref (cdc12-bank cpu) +bank-b+)))
        (declare (type (unsigned-byte 16) ber bxr) (type (unsigned-byte 8) b))
        (cond
          ((= ber bxr)
           (setf (cdc12-buf-active cpu) +buf-idle+
                 (cdc12-ipend cpu) (logior (cdc12-ipend cpu) 1)))
          ((= act +buf-in+)
           (when (/= (cdc12-buf-ready cpu) 0)
             (cdc12-mem-wr cpu b ber (cdc12-buf-data cpu))
             (setf (cdc12-buf-ready cpu) 0
                   (cdc12-ber cpu) (logand (+ ber 1) #o7777))
             (when (= (cdc12-ber cpu) bxr)
               (setf (cdc12-buf-active cpu) +buf-idle+
                     (cdc12-ipend cpu) (logior (cdc12-ipend cpu) 1)))))
          ((= act +buf-out+)
           (when (= (cdc12-buf-ready cpu) 0)
             (setf (cdc12-buf-data cpu) (cdc12-mem-rd cpu b ber)
                   (cdc12-buf-ready cpu) 1
                   (cdc12-ber cpu) (logand (+ ber 1) #o7777))
             (when (= (cdc12-ber cpu) bxr)
               (setf (cdc12-buf-active cpu) +buf-idle+
                     (cdc12-ipend cpu) (logior (cdc12-ipend cpu) 1)))))))))
  nil)

;;; ---- CDC 160-A 4-Line Interrupt Controller ([CDC160ARM] ch. III) -----------
;;; Interrupt vectors in Bank 0: line 0 -> 0010, line 1 -> 0020, line 2 -> 0030, line 3 -> 0040.
;;; Stores P at vector cell, sets r-bank = 0, locks out further interrupts (ILOCK = 1),
;;; and resumes at vector + 1. CIL (01 20) clears ILOCK.

(defun cdc12-raise-irq (cpu line)
  "Assert 160-A interrupt line LINE (0..3 -> octal vectors 0010, 0020, 0030, 0040)."
  (declare (type cdc12 cpu) (type (unsigned-byte 8) line))
  (let ((bit (ash 1 (logand line 3))))
    (setf (cdc12-ipend cpu) (logior (cdc12-ipend cpu) bit)))
  nil)

(defun cdc12-clear-irq (cpu line)
  "Deassert 160-A interrupt line LINE (0..3)."
  (declare (type cdc12 cpu) (type (unsigned-byte 8) line))
  (let ((bit (ash 1 (logand line 3))))
    (setf (cdc12-ipend cpu) (logand (cdc12-ipend cpu) (logxor #x0F bit))))
  nil)

(defun cdc12-deliver-irq (cpu)
  "Deliver highest-priority pending 160-A interrupt if ILOCK=0. Returns 1 if taken, 0 else."
  (declare (type cdc12 cpu))
  (when (/= (cdc12-ilock cpu) 0)
    (return-from cdc12-deliver-irq (the (unsigned-byte 8) 0)))
  (let ((active (logand (cdc12-ipend cpu) (cdc12-imask cpu))))
    (declare (type (unsigned-byte 8) active))
    (when (= active 0)
      (return-from cdc12-deliver-irq (the (unsigned-byte 8) 0)))
    (let ((line (cond ((/= (logand active 1) 0) 0)
                      ((/= (logand active 2) 0) 1)
                      ((/= (logand active 4) 0) 2)
                      (t 3))))
      (declare (type (unsigned-byte 8) line))
      (let ((vec (the (unsigned-byte 16) (+ #o10 (* line #o10)))))
        (declare (type (unsigned-byte 16) vec))
        (cdc12-mem-wr cpu 0 vec (logand (cdc12-pc cpu) #o7777))
        (setf (cdc12-ipend cpu) (logand (cdc12-ipend cpu) (logxor #x0F (ash 1 line)))
              (cdc12-ilock cpu) 1
              (aref (cdc12-bank cpu) +bank-r+) 0
              (cdc12-pc cpu) (logand (+ vec 1) #o7777)
              (cdc12-npc cpu) (logand (+ vec 1) #o7777))
        (the (unsigned-byte 8) 1)))))

;;; ---- PP 24-Channel R/W/F/A/D State Machine ([C6000HR], [C170HR] 4-72..74) --

(defun cdc12-chan-valid-p (ch)
  (declare (type (unsigned-byte 32) ch))
  (< ch +cdc12-max-chans+))

(defun cdc12-sys-chan-active (cpu ch)
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (the (unsigned-byte 32) (if (cdc12-chan-valid-p ch) (aref (cdc12-ch-active cpu) ch) 0)))

(defun cdc12-sys-chan-full (cpu ch)
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (the (unsigned-byte 32) (if (cdc12-chan-valid-p ch) (aref (cdc12-ch-full cpu) ch) 0)))

(defun cdc12-sys-chan-activate (cpu ch)
  "Activate PP channel CH (ACN): sets Active=1."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (when (cdc12-chan-valid-p ch)
    (setf (aref (cdc12-ch-active cpu) ch) 1))
  nil)

(defun cdc12-sys-chan-disconnect (cpu ch)
  "Disconnect PP channel CH (DCN): clears Active, Full, and transfer direction."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (when (cdc12-chan-valid-p ch)
    (setf (aref (cdc12-ch-active cpu) ch) 0
          (aref (cdc12-ch-full cpu) ch) 0
          (aref (cdc12-ch-dir cpu) ch) +ch-idle+))
  nil)

(defun cdc12-sys-chan-function (cpu ch code)
  "Send 12-bit function CODE on PP channel CH (FAN/FNC); latches ch-func and returns 1."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch code))
  (if (cdc12-chan-valid-p ch)
      (progn
        (setf (aref (cdc12-ch-func cpu) ch) (logand code #o7777))
        (the (unsigned-byte 32) 1))
      (the (unsigned-byte 32) 0)))

(defun cdc12-sys-chan-in (cpu ch)
  "Read 12-bit word from PP channel CH (IAN/IAM); returns >07777 if not active+full."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (if (and (cdc12-chan-valid-p ch)
           (/= (aref (cdc12-ch-active cpu) ch) 0)
           (/= (aref (cdc12-ch-full cpu) ch) 0))
      (let ((w (aref (cdc12-ch-data cpu) ch)))
        (setf (aref (cdc12-ch-full cpu) ch) 0
              (aref (cdc12-ch-dir cpu) ch) +ch-in+)
        (the (unsigned-byte 32) (logand w #o7777)))
      (the (unsigned-byte 32) #x10000)))

(defun cdc12-sys-chan-out (cpu ch w)
  "Write 12-bit word W to PP channel CH (OAN/OAM); returns 1 if accepted, 0 if hung."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch w))
  (if (and (cdc12-chan-valid-p ch)
           (/= (aref (cdc12-ch-active cpu) ch) 0)
           (= (aref (cdc12-ch-full cpu) ch) 0))
      (progn
        (setf (aref (cdc12-ch-data cpu) ch) (logand w #o7777)
              (aref (cdc12-ch-full cpu) ch) 1
              (aref (cdc12-ch-dir cpu) ch) +ch-out+)
        (the (unsigned-byte 32) 1))
      (the (unsigned-byte 32) 0)))

;;; ---- Device-side PP Channel Helpers ----------------------------------------

(defun cdc12-dev-put (cpu ch word)
  "External device puts 12-bit WORD onto PP channel CH and marks Full=1."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch) (type (unsigned-byte 16) word))
  (when (cdc12-chan-valid-p ch)
    (setf (aref (cdc12-ch-data cpu) ch) (logand word #o7777)
          (aref (cdc12-ch-full cpu) ch) 1
          (aref (cdc12-ch-dir cpu) ch) +ch-in+))
  nil)

(defun cdc12-dev-get (cpu ch)
  "External device reads 12-bit word from PP channel CH and clears Full=0."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch))
  (if (cdc12-chan-valid-p ch)
      (let ((w (aref (cdc12-ch-data cpu) ch)))
        (setf (aref (cdc12-ch-full cpu) ch) 0)
        (the (unsigned-byte 16) (logand w #o7777)))
      (the (unsigned-byte 16) 0)))

(defun cdc12-dev-set-status (cpu ch status)
  "Set 12-bit device status register on PP channel CH."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch) (type (unsigned-byte 16) status))
  (when (cdc12-chan-valid-p ch)
    (setf (aref (cdc12-ch-status cpu) ch) (logand status #o7777)))
  nil)

;;; ---- PP-to-CP Exchange Jump Trigger & Deadstart ([C170HR] 4-67, 4-75) ------

(defun cdc12-sys-exchange (cpu addr kind)
  "Latch PP-initiated Exchange Jump (KIND: 0=EXN, 1=MXN, 2=MAN) at 18-bit CM address ADDR.
Returns 1 when accepted, 0 if a previous exchange is still pending."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) addr kind))
  (if (/= (cdc12-xj-pending cpu) 0)
      (the (unsigned-byte 32) 0)
      (progn
        (setf (cdc12-xj-pending cpu) 1
              (cdc12-xj-kind cpu) (logand kind 3)
              (cdc12-xj-addr cpu) (wrap 18 addr))
        (the (unsigned-byte 32) 1))))

(defun cdc12-ack-exchange (cpu)
  "Acknowledge and clear pending PP exchange jump request after CP executes it."
  (declare (type cdc12 cpu))
  (setf (cdc12-xj-pending cpu) 0)
  nil)

(defun cdc12-deadstart (cpu ch count)
  "Initiate PP deadstart sequence on channel CH for COUNT words ([C170HR] 4-75)."
  (declare (type cdc12 cpu) (type (unsigned-byte 32) ch count))
  (setf (cdc12-sys-mode cpu) 1
        (cdc12-ds-active cpu) 1
        (cdc12-pc cpu) 0
        (cdc12-npc cpu) 0
        (aref (cdc12-r cpu) +ra+) (wrap 18 count)
        (cdc12-blk cpu) 0
        (cdc12-stop cpu) +stop-run+
        (cdc12-wait cpu) 0
        (cdc12-exc cpu) 0)
  (cdc12-sys-chan-activate cpu ch)
  nil)

(defun cdc12-reset-sys (cpu p)
  "Reset CDC 12-bit processor into system mode at 12-bit address P."
  (declare (type cdc12 cpu) (type (unsigned-byte 16) p))
  (setf (aref (cdc12-r cpu) +ra+) 0
        (cdc12-pc cpu) (logand p #o7777)
        (cdc12-npc cpu) (logand p #o7777)
        (cdc12-ber cpu) 0
        (cdc12-bxr cpu) 0
        (cdc12-stop cpu) +stop-run+
        (cdc12-wait cpu) 0
        (cdc12-blk cpu) 0
        (cdc12-blkop cpu) 0
        (cdc12-exc cpu) 0
        (cdc12-refused cpu) 0
        (cdc12-sys-mode cpu) 1
        (cdc12-buf-active cpu) +buf-idle+
        (cdc12-buf-func cpu) 0
        (cdc12-buf-data cpu) 0
        (cdc12-buf-ready cpu) 0
        (cdc12-ilock cpu) 0
        (cdc12-ipend cpu) 0
        (cdc12-imask cpu) #x0F
        (cdc12-xj-pending cpu) 0
        (cdc12-xj-kind cpu) 0
        (cdc12-xj-addr cpu) 0
        (cdc12-cp-pc cpu) 0
        (cdc12-ds-active cpu) 0)
  (dotimes (i 4) (setf (aref (cdc12-bank cpu) i) 0))
  (dotimes (ch +cdc12-max-chans+)
    (setf (aref (cdc12-ch-active cpu) ch) 0
          (aref (cdc12-ch-full cpu) ch) 0
          (aref (cdc12-ch-dir cpu) ch) +ch-idle+
          (aref (cdc12-ch-data cpu) ch) 0
          (aref (cdc12-ch-func cpu) ch) 0
          (aref (cdc12-ch-status cpu) ch) 0))
  nil)
