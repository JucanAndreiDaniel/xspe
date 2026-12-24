;;;; mfp.lisp - MC68901 Multi-Function Peripheral (timers A-D and vectored IRQs).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Mapped on odd bytes at $FFFA01-$FFFA2F (24 registers):
;;;;   0 ($01) GPIP   1 ($03) AER    2 ($05) DDR
;;;;   3 ($07) IERA   4 ($09) IERB   5 ($0B) IPRA   6 ($0D) IPRB
;;;;   7 ($0F) ISRA   8 ($11) ISRB   9 ($13) IMRA  10 ($15) IMRB
;;;;  11 ($17) VR    12 ($19) TACR  13 ($1B) TBCR  14 ($1D) TCDCR
;;;;  15 ($1F) TADR  16 ($21) TBDR  17 ($23) TCDR  18 ($25) TDDR
;;;;  19..23 ($27..$2F) USART registers (stored, minimal ready status)
;;;;
;;;; Timer channels:
;;;;   Timer A -> IPRA bit 5 (MFP channel 13, default vector $4D)
;;;;   Timer B -> IPRA bit 0 (MFP channel  8, default vector $48, event-count = HBlank/DE)
;;;;   Timer C -> IPRB bit 5 (MFP channel  5, default vector $45)
;;;;   Timer D -> IPRB bit 4 (MFP channel  4, default vector $44)

(in-package :sys.st)

(defconstant +mfp-gpip+  0)
(defconstant +mfp-aer+   1)
(defconstant +mfp-ddr+   2)
(defconstant +mfp-iera+  3)
(defconstant +mfp-ierb+  4)
(defconstant +mfp-ipra+  5)
(defconstant +mfp-iprb+  6)
(defconstant +mfp-isra+  7)
(defconstant +mfp-isrb+  8)
(defconstant +mfp-imra+  9)
(defconstant +mfp-imrb+  10)
(defconstant +mfp-vr+    11)
(defconstant +mfp-tacr+  12)
(defconstant +mfp-tbcr+  13)
(defconstant +mfp-tcdcr+ 14)
(defconstant +mfp-tadr+  15)
(defconstant +mfp-tbdr+  16)
(defconstant +mfp-tcdr+  17)
(defconstant +mfp-tddr+  18)
(defconstant +mfp-tsr+   22)

(declaim (type (simple-array u8 (24)) *mfp-regs*)
         (type (simple-array u8 (4)) *mfp-tcnt* *mfp-tlatch*)
         (type (simple-array u16 (4)) *mfp-tpre*))

(defparameter *mfp-regs*   (make-array 24 :element-type 'u8 :initial-element 0))
(defparameter *mfp-tcnt*   (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *mfp-tlatch* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *mfp-tpre*   (make-array 4 :element-type 'u16 :initial-element 0))

(defun mfp-prescaler (code)
  "MC68901 timer delay prescaler for mode bits 2..0 (1..7), or 0 when stopped/event-count"
  (declare (type u8 code))
  (case (logand code 7)
    (1 4)
    (2 10)
    (3 16)
    (4 50)
    (5 64)
    (6 100)
    (7 200)
    (t 0)))

(defun mfp-highest-pending ()
  "highest pending unmasked MFP interrupt channel (15..0), or -1 if none"
  (let* ((pa (logand (aref *mfp-regs* +mfp-ipra+) (aref *mfp-regs* +mfp-imra+)))
         (pb (logand (aref *mfp-regs* +mfp-iprb+) (aref *mfp-regs* +mfp-imrb+)))
         (sa (aref *mfp-regs* +mfp-isra+))
         (sb (aref *mfp-regs* +mfp-isrb+))
         (seoi (logand (ash (aref *mfp-regs* +mfp-vr+) -3) 1))
         (pend (logior (ash pa 8) pb))
         (inserv (if (= seoi 1) (logior (ash sa 8) sb) 0))
         (found -1))
    (declare (type u8 pa pb sa sb seoi) (type u16 pend inserv) (type s32 found))
    (loop for ch from 15 downto 0 do
      (when (/= (logand (ash inserv (- ch)) 1) 0)
        (return))
      (when (/= (logand (ash pend (- ch)) 1) 0)
        (setq found ch)
        (return)))
    found))

(defun st-update-irq ()
  "recompute the 68000's IPL pin from MFP (IPL 6), VBlank (IPL 4), and HBlank (IPL 2)"
  (let ((lvl 0))
    (declare (type u8 lvl))
    (cond
      ((>= (mfp-highest-pending) 0) (setq lvl 6))
      ((/= *vbl-pending* 0) (setq lvl 4))
      ((/= *hbl-pending* 0) (setq lvl 2)))
    (setf (m68k-irq *cpu*) lvl))
  nil)

(defun mfp-power-on ()
  "reset MC68901 MFP state"
  (dotimes (i 24) (setf (aref *mfp-regs* i) 0))
  (dotimes (i 4)
    (setf (aref *mfp-tcnt* i) 0
          (aref *mfp-tlatch* i) 0
          (aref *mfp-tpre* i) 0))
  ;; GPIP bit 7 = 1 (colour monitor detect), VR = $40 (standard ST vector base), TSR bit 7 = TX empty
  (setf (aref *mfp-regs* +mfp-gpip+) #x80
        (aref *mfp-regs* +mfp-vr+) #x40
        (aref *mfp-regs* +mfp-tsr+) #x80)
  (setq *mfp-accum* 0)
  nil)

(defun mfp-raise-channel (ch)
  "raise MFP interrupt channel CH (0..15) if enabled in IERA/IERB"
  (declare (type u8 ch))
  (if (>= ch 8)
      (let ((bit (ash 1 (- ch 8))))
        (declare (type u8 bit))
        (when (/= (logand (aref *mfp-regs* +mfp-iera+) bit) 0)
          (setf (aref *mfp-regs* +mfp-ipra+) (logior (aref *mfp-regs* +mfp-ipra+) bit))
          (st-update-irq)))
      (let ((bit (ash 1 ch)))
        (declare (type u8 bit))
        (when (/= (logand (aref *mfp-regs* +mfp-ierb+) bit) 0)
          (setf (aref *mfp-regs* +mfp-iprb+) (logior (aref *mfp-regs* +mfp-iprb+) bit))
          (st-update-irq))))
  nil)

(defun mfp-timer-mode (idx)
  "control nibble for timer IDX (0=A, 1=B, 2=C, 3=D)"
  (declare (type u8 idx))
  (case idx
    (0 (logand (aref *mfp-regs* +mfp-tacr+) #x0F))
    (1 (logand (aref *mfp-regs* +mfp-tbcr+) #x0F))
    (2 (logand (ash (aref *mfp-regs* +mfp-tcdcr+) -4) #x07))
    (t (logand (aref *mfp-regs* +mfp-tcdcr+) #x07))))

(defun mfp-timer-channel (idx)
  (declare (type u8 idx))
  (case idx
    (0 13)
    (1 8)
    (2 5)
    (t 4)))

(defun mfp-timer-decrement (idx)
  "decrement timer IDX (0..3) once; reload and raise IRQ on underflow (1 -> 0)"
  (declare (type u8 idx))
  (let ((c (aref *mfp-tcnt* idx)))
    (declare (type u8 c))
    (if (= c 1)
        (progn
          (setf (aref *mfp-tcnt* idx) (aref *mfp-tlatch* idx))
          (mfp-raise-channel (mfp-timer-channel idx)))
        (setf (aref *mfp-tcnt* idx) (wrap 8 (- c 1)))))
  nil)

(defun mfp-timer-b-pulse ()
  "clock MFP Timer B when configured in event-count mode (TBCR == 8, Display Enable / HBlank)"
  (when (= (logand (aref *mfp-regs* +mfp-tbcr+) #x0F) 8)
    (mfp-timer-decrement 1))
  nil)

(defun mfp-tick (cpu-cycles)
  "advance MC68901 delay-mode timers A-D by CPU-CYCLES of the 8.021 MHz CPU clock"
  (declare (type u32 cpu-cycles))
  (setq *mfp-accum* (+ *mfp-accum* (* cpu-cycles 24576)))
  (let ((ticks (floor *mfp-accum* 80212)))
    (declare (type u32 ticks))
    (when (> ticks 0)
      (setq *mfp-accum* (- *mfp-accum* (* ticks 80212)))
      (dotimes (idx 4)
        (let* ((mode (mfp-timer-mode idx))
               (div (if (and (>= mode 1) (<= mode 7)) (mfp-prescaler mode) 0)))
          (declare (type u8 mode) (type u16 div))
          (when (> div 0)
            (let ((acc (+ (aref *mfp-tpre* idx) ticks)))
              (declare (type u32 acc))
              (loop while (>= acc div) do
                (setq acc (- acc div))
                (mfp-timer-decrement idx))
              (setf (aref *mfp-tpre* idx) (wrap 16 acc))))))))
  nil)

;; the MC68901's 24 registers by their numbers (+MFP-...+)
(defdevice mfp :size 32 :width 8)
;; bit 7 reads the monitor's kind: 0 in mono (mode 2), 1 in the colour modes
(defdevreg mfp gpip   0 :place (aref *mfp-regs* 0)
  :read (if (= *vid-mode* 2) (logand (aref *mfp-regs* 0) #x7F) (logior (aref *mfp-regs* 0) #x80)))
(defdevreg mfp aer    1 :place (aref *mfp-regs* 1))
(defdevreg mfp ddr    2 :place (aref *mfp-regs* 2))
(defdevreg mfp iera   3 :place (aref *mfp-regs* 3)
  :write ((setf (aref *mfp-regs* 5) (logand (aref *mfp-regs* 5) v))
          (st-update-irq)))
(defdevreg mfp ierb   4 :place (aref *mfp-regs* 4)
  :write ((setf (aref *mfp-regs* 6) (logand (aref *mfp-regs* 6) v))
          (st-update-irq)))
;; pending and in service: a 0 written clears the bit, a 1 leaves it
(defdevreg mfp ipra   5 :place (aref *mfp-regs* 5) :fields ((channels 0 8 :w0c))
  :write ((st-update-irq)))
(defdevreg mfp iprb   6 :place (aref *mfp-regs* 6) :fields ((channels 0 8 :w0c))
  :write ((st-update-irq)))
(defdevreg mfp isra   7 :place (aref *mfp-regs* 7) :fields ((channels 0 8 :w0c))
  :write ((st-update-irq)))
(defdevreg mfp isrb   8 :place (aref *mfp-regs* 8) :fields ((channels 0 8 :w0c))
  :write ((st-update-irq)))
(defdevreg mfp imra   9 :place (aref *mfp-regs* 9)
  :write ((st-update-irq)))
(defdevreg mfp imrb  10 :place (aref *mfp-regs* 10)
  :write ((st-update-irq)))
;; bit 3 = 0, automatic end of interrupt, clears the in-service registers
(defdevreg mfp vr    11 :place (aref *mfp-regs* 11) :keep #xF8
  :write ((when (= (logand v #x08) 0)
            (setf (aref *mfp-regs* 7) 0
                  (aref *mfp-regs* 8) 0))
          (st-update-irq)))
(defdevreg mfp tacr  12 :place (aref *mfp-regs* 12) :keep #x1F
  :write ((setf (aref *mfp-tpre* 0) 0)))
(defdevreg mfp tbcr  13 :place (aref *mfp-regs* 13) :keep #x1F
  :write ((setf (aref *mfp-tpre* 1) 0)))
(defdevreg mfp tcdcr 14 :place (aref *mfp-regs* 14) :keep #x77
  :write ((setf (aref *mfp-tpre* 2) 0
                (aref *mfp-tpre* 3) 0)))
;; TADR to TDDR: a write is the latch, and the live counter too while the timer is stopped; a read is the counter
(defdevreg mfp tdr   (15 :count 4) :place (aref *mfp-tlatch* i) :read (aref *mfp-tcnt* i)
  :write ((when (= (mfp-timer-mode i) 0)
            (setf (aref *mfp-tcnt* i) v))))
(defdevreg mfp scr   19 :place (aref *mfp-regs* 19))
(defdevreg mfp ucr   20 :place (aref *mfp-regs* 20))
(defdevreg mfp rsr   21 :place (aref *mfp-regs* 21))
(defdevreg mfp tsr   22 :place (aref *mfp-regs* 22))
(defdevreg mfp udr   23 :place (aref *mfp-regs* 23))
(define-device-access mfp)

(defun mfp-read8 (reg)
  "read MC68901 register REG (0..23)"
  (declare (type u8 reg))
  (if (< reg 24) (mfp-read reg) 0))

(defun mfp-write8 (reg v)
  "write MC68901 register REG (0..23)"
  (declare (type u8 reg v))
  (when (< reg 24) (mfp-write reg v))
  nil)

(defun mfp-iack ()
  "acknowledge highest pending MFP interrupt -> vector number (or spurious)"
  (let ((ch (mfp-highest-pending)))
    (declare (type s32 ch))
    (if (< ch 0)
        +ivec-spurious+
        (let ((seoi (logand (ash (aref *mfp-regs* +mfp-vr+) -3) 1))
              (base (logand (aref *mfp-regs* +mfp-vr+) #xF0)))
          (declare (type u8 seoi base))
          (if (>= ch 8)
              (let ((bit (ash 1 (- ch 8))))
                (declare (type u8 bit))
                (setf (aref *mfp-regs* +mfp-ipra+) (logand (aref *mfp-regs* +mfp-ipra+) (logxor bit #xFF)))
                (when (= seoi 1)
                  (setf (aref *mfp-regs* +mfp-isra+) (logior (aref *mfp-regs* +mfp-isra+) bit))))
              (let ((bit (ash 1 ch)))
                (declare (type u8 bit))
                (setf (aref *mfp-regs* +mfp-iprb+) (logand (aref *mfp-regs* +mfp-iprb+) (logxor bit #xFF)))
                (when (= seoi 1)
                  (setf (aref *mfp-regs* +mfp-isrb+) (logior (aref *mfp-regs* +mfp-isrb+) bit)))))
          (st-update-irq)
          (logior base (logand ch #x0F))))))
