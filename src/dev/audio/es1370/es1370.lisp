;;;; es1370.lisp - Ensoniq AudioPCI ES1370 PCI sound card with AK4531 mixer codec.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Ensoniq ES1370 / AudioPCI Hardware Specification ([ES1370]); register bit
;;;; positions and interrupt-acknowledgement semantics cross-checked against
;;;; Linux ALSA sound/pci/ens1370.c and QEMU hw/audio/es1370.c conventions
;;;; *(unverified against original Ensoniq silicon manual)*.
;;;;
;;;; 64-byte PCI I/O BAR0:
;;;;   00h  CONTROL      (DAC1_EN=6, DAC2_EN=5, ADC_EN=4, UART_EN=3, CDC_EN=1,
;;;;                      WTSRSEL=13:12, PCLKDIV=28:16)
;;;;   04h  STATUS (RO)  (INTR=31, CSTAT=10, CBUSY=9, CWRIP=8, UART=3,
;;;;                      DAC1=2, DAC2=1, ADC=0)
;;;;   08h  UART         (08h Data, 09h Status/Control, 0Ah Reserved)
;;;;   0Ch  MEMPAGE      (bits 3:0 select 16-byte page at 30h..3Fh)
;;;;   10h  CODEC (WO)   (AK4531 write: addr in bits 15:8, data in bits 7:0)
;;;;   20h  SCTRL        (P1/P2/R1 formats bits 5:0, INT_EN bits 10:8, PAUSE 12:11,
;;;;                      LOOP_SEL 15:13)
;;;;   24h  DAC1_SCOUNT  (low16 reload count, high16 current remaining count)
;;;;   28h  DAC2_SCOUNT
;;;;   2Ch  ADC_SCOUNT
;;;;   30h..3Fh  Page-multiplexed registers:
;;;;     MEMPAGE = 0Ch: 30h DAC1 Frame Addr, 34h DAC1 Frame Size/Count,
;;;;                    38h DAC2 Frame Addr, 3Ch DAC2 Frame Size/Count
;;;;     MEMPAGE = 0Dh: 30h ADC Frame Addr,  34h ADC Frame Size/Count
;;;;
;;;; Clearing SCTRL.P1_INT_EN / P2_INT_EN / R1_INT_EN acknowledges (clears) the
;;;; corresponding STATUS.DAC1 / DAC2 / ADC interrupt bit *(unverified)*.
;;;;
;;;; Not described yet: MIDI UART FIFO framing/loopback, gameport joystick,
;;;; and sample-rate resampling between DAC1 (WTSRSEL) and DAC2 (PCLKDIV).

(in-package :dev.audio.es1370)

(defconstant +es-ch-dac1+ 0)
(defconstant +es-ch-dac2+ 1)
(defconstant +es-ch-adc+  2)

;; CONTROL register bits ([ES1370] *(unverified)*)
(defconstant +ctrl-cdc-en+  #x00000002)
(defconstant +ctrl-uart-en+ #x00000008)
(defconstant +ctrl-adc-en+  #x00000010)
(defconstant +ctrl-dac2-en+ #x00000020)
(defconstant +ctrl-dac1-en+ #x00000040)

;; STATUS register bits ([ES1370] *(unverified)*)
(defconstant +stat-adc+  #x00000001)
(defconstant +stat-dac2+ #x00000002)
(defconstant +stat-dac1+ #x00000004)
(defconstant +stat-uart+ #x00000008)
(defconstant +stat-intr+ #x80000000)

;; SCTRL register bits ([ES1370] *(unverified)*)
(defconstant +sc-p1-int-en+ #x00000100)
(defconstant +sc-p2-int-en+ #x00000200)
(defconstant +sc-r1-int-en+ #x00000400)
(defconstant +sc-p1-pause+  #x00000800)
(defconstant +sc-p2-pause+  #x00001000)
(defconstant +sc-p1-loop+   #x00002000)
(defconstant +sc-p2-loop+   #x00004000)
(defconstant +sc-r1-loop+   #x00008000)

(defstruct (es1370 (:include dev))
  (control 0 :type u32)
  (status 0 :type u32)
  (uart-data 0 :type u32)
  (uart-ctrl 0 :type u32)
  (uart-res 0 :type u32)
  (mempage 0 :type u32)
  (sctrl 0 :type u32)
  ;; Per-channel (0=DAC1, 1=DAC2, 2=ADC) sample count & DMA frame registers
  (scount (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (frame-addr (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (frame-size (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  (byte-pos (make-array 3 :element-type 'u32 :initial-element 0) :type (simple-array u32 (3)))
  ;; General 16-page x 4-dword internal memory pages for non-DMA pages
  (pages (make-array 64 :element-type 'u32 :initial-element 0) :type (simple-array u32 (64)))
  ;; AK4531 codec 32 registers (00h..19h)
  (codec (make-array 32 :element-type 'u8 :initial-element 0) :type (simple-array u8 (32)))
  ;; Output tracking
  (last-l 0 :type s32)
  (last-r 0 :type s32)
  (frames-played 0 :type u64))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline es1370-dma-read8 es1370-dma-write8 es1370-sample-out))

(defun es1370-dma-read8 (e pa)
  (declare (type es1370 e) (type u64 pa) (ignore e))
  (dev-dma-read8 pa))

(defun es1370-dma-write8 (e pa v)
  (declare (type es1370 e) (type u64 pa) (type u32 v) (ignore e))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun es1370-sample-out (e l r)
  "Called for each mixed 16-bit signed stereo PCM frame (L, R)."
  (declare (type es1370 e) (type s32 l r) (ignore e l r))
  nil)

(defun dma-rd16 (e pa)
  (declare (type es1370 e) (type u64 pa))
  (logior (es1370-dma-read8 e pa) (ash (es1370-dma-read8 e (+ pa 1)) 8)))

;;; ---- Interrupts & Codec ---------------------------------------------------------------------

(defun es-irq-update (e)
  (declare (type es1370 e))
  (let* ((st (logand (es1370-status e) #x7FFFFFFF))
         (any (/= (logand st (logior +stat-adc+ +stat-dac2+ +stat-dac1+ +stat-uart+)) 0)))
    (declare (type u32 st))
    (setf (es1370-status e) (if any (logior st +stat-intr+) st)
          (dev-irq e) (if any 1 0)))
  nil)

(defun es1370-line (e)
  (declare (type es1370 e))
  (dev-irq e))

(defun es1370-codec-reg (e idx)
  "Read AK4531 codec register IDX (0..31)."
  (declare (type es1370 e) (type u32 idx))
  (aref (es1370-codec e) (logand idx 31)))

(defun es-codec-write (e v)
  "AK4531 serial codec write: register address in bits 15:8, data in bits 7:0."
  (declare (type es1370 e) (type u32 v))
  (let ((addr (ldb (byte 8 8) v)) (data (logand v #xFF)))
    (declare (type u32 addr data))
    (when (< addr 32)
      (setf (aref (es1370-codec e) addr) data)))
  nil)

;;; ---- Page-Multiplexed Frame Registers (30h..3Fh) --------------------------------------------

(defun es-frame-read (e idx)
  "Read 32-bit word IDX (0..3) at offset 30h..3Ch for current MEMPAGE."
  (declare (type es1370 e) (type u32 idx))
  (let ((pg (logand (es1370-mempage e) #xF)))
    (declare (type u32 pg))
    (cond
      ((= pg #xC)
       (case idx
         (0 (aref (es1370-frame-addr e) +es-ch-dac1+))
         (1 (aref (es1370-frame-size e) +es-ch-dac1+))
         (2 (aref (es1370-frame-addr e) +es-ch-dac2+))
         (t (aref (es1370-frame-size e) +es-ch-dac2+))))
      ((= pg #xD)
       (case idx
         (0 (aref (es1370-frame-addr e) +es-ch-adc+))
         (1 (aref (es1370-frame-size e) +es-ch-adc+))
         (t (aref (es1370-pages e) (+ (* pg 4) idx)))))
      (t (aref (es1370-pages e) (+ (* pg 4) idx))))))

(defun es-frame-write (e idx v mask)
  "Write 32-bit word IDX (0..3) at offset 30h..3Ch for current MEMPAGE."
  (declare (type es1370 e) (type u32 idx v mask))
  (let ((pg (logand (es1370-mempage e) #xF)))
    (declare (type u32 pg))
    (cond
      ((= pg #xC)
       (case idx
         (0 (setf (aref (es1370-frame-addr e) +es-ch-dac1+)
                  (dev-merge (aref (es1370-frame-addr e) +es-ch-dac1+) v mask)))
         (1 (setf (aref (es1370-frame-size e) +es-ch-dac1+)
                  (dev-merge (aref (es1370-frame-size e) +es-ch-dac1+) v mask)
                  (aref (es1370-byte-pos e) +es-ch-dac1+) 0))
         (2 (setf (aref (es1370-frame-addr e) +es-ch-dac2+)
                  (dev-merge (aref (es1370-frame-addr e) +es-ch-dac2+) v mask)))
         (t (setf (aref (es1370-frame-size e) +es-ch-dac2+)
                  (dev-merge (aref (es1370-frame-size e) +es-ch-dac2+) v mask)
                  (aref (es1370-byte-pos e) +es-ch-dac2+) 0))))
      ((= pg #xD)
       (case idx
         (0 (setf (aref (es1370-frame-addr e) +es-ch-adc+)
                  (dev-merge (aref (es1370-frame-addr e) +es-ch-adc+) v mask)))
         (1 (setf (aref (es1370-frame-size e) +es-ch-adc+)
                  (dev-merge (aref (es1370-frame-size e) +es-ch-adc+) v mask)
                  (aref (es1370-byte-pos e) +es-ch-adc+) 0))
         (t (setf (aref (es1370-pages e) (+ (* pg 4) idx))
                  (dev-merge (aref (es1370-pages e) (+ (* pg 4) idx)) v mask)))))
      (t (setf (aref (es1370-pages e) (+ (* pg 4) idx))
               (dev-merge (aref (es1370-pages e) (+ (* pg 4) idx)) v mask)))))
  nil)

;;; ---- DMA Audio Engine -----------------------------------------------------------------------

(defun es-ch-enabled-p (e ch)
  (declare (type es1370 e) (type u32 ch))
  (let ((ctrl (es1370-control e)) (sc (es1370-sctrl e)))
    (declare (type u32 ctrl sc))
    (case ch
      (0 (and (logbitp 6 ctrl) (not (logbitp 11 sc)))) ; DAC1_EN & !P1_PAUSE
      (1 (and (logbitp 5 ctrl) (not (logbitp 12 sc)))) ; DAC2_EN & !P2_PAUSE
      (t (logbitp 4 ctrl)))))                          ; ADC_EN

(defun es-ch-fmt (e ch)
  "Return 2-bit format for channel CH: bit 0 = stereo, bit 1 = 16-bit."
  (declare (type es1370 e) (type u32 ch))
  (ldb (byte 2 (* ch 2)) (es1370-sctrl e)))

(defun es-ch-tick-scount (e ch)
  "Decrement channel CH sample countdown; reload and raise STATUS interrupt when it hits 0."
  (declare (type es1370 e) (type u32 ch))
  (let* ((w (aref (es1370-scount e) ch))
         (reload (logand w #xFFFF))
         (cur (ldb (byte 16 16) w)))
    (declare (type u32 w reload cur))
    (if (= cur 0)
        (progn
          (setf (aref (es1370-scount e) ch) (logior reload (ash reload 16)))
          (let ((sc (es1370-sctrl e)))
            (declare (type u32 sc))
            (cond
              ((and (= ch +es-ch-dac1+) (logbitp 8 sc))
               (setf (es1370-status e) (logior (es1370-status e) +stat-dac1+))
               (when (logbitp 13 sc) (setf (es1370-sctrl e) (logior sc +sc-p1-pause+))))
              ((and (= ch +es-ch-dac2+) (logbitp 9 sc))
               (setf (es1370-status e) (logior (es1370-status e) +stat-dac2+))
               (when (logbitp 14 sc) (setf (es1370-sctrl e) (logior sc +sc-p2-pause+))))
              ((and (= ch +es-ch-adc+) (logbitp 10 sc))
               (setf (es1370-status e) (logior (es1370-status e) +stat-adc+)))))
          (es-irq-update e))
        (setf (aref (es1370-scount e) ch) (logior reload (ash (- cur 1) 16)))))
  nil)

(defun es-fetch-dac (e ch side)
  "Fetch one 16-bit signed sample for DAC channel CH (SIDE 0=L, 1=R); advances DMA on SIDE 1."
  (declare (type es1370 e) (type u32 ch side))
  (unless (es-ch-enabled-p e ch) (return-from es-fetch-dac 0))
  (let* ((fmt (es-ch-fmt e ch))
         (stereo-p (logbitp 0 fmt))
         (s16-p (logbitp 1 fmt))
         (bsize (* 4 (+ (logand (aref (es1370-frame-size e) ch) #xFFFF) 1)))
         (pos (aref (es1370-byte-pos e) ch))
         (base (aref (es1370-frame-addr e) ch))
         (step (if s16-p (if stereo-p 4 2) (if stereo-p 2 1)))
         (off (if (and stereo-p (= side 1)) (if s16-p 2 1) 0))
         (pa (+ base (mod (+ pos off) bsize)))
         (val (if s16-p
                  (sext 16 (dma-rd16 e pa))
                  (sext 16 (ash (logxor (es1370-dma-read8 e pa) #x80) 8)))))
    (declare (type u32 fmt bsize pos step off) (type u64 base pa) (type s32 val))
    (when (= side 1)
      (let ((npos (mod (+ pos step) bsize)))
        (declare (type u32 npos))
        (setf (aref (es1370-byte-pos e) ch) npos
              (aref (es1370-frame-size e) ch)
              (dpb (logand (ash npos -2) #xFFFF) (byte 16 16) (aref (es1370-frame-size e) ch))))
      (es-ch-tick-scount e ch))
    val))

(defun es-step-adc (e)
  (declare (type es1370 e))
  (when (es-ch-enabled-p e +es-ch-adc+)
    (let* ((fmt (es-ch-fmt e +es-ch-adc+))
           (step (if (logbitp 1 fmt) (if (logbitp 0 fmt) 4 2) (if (logbitp 0 fmt) 2 1)))
           (bsize (* 4 (+ (logand (aref (es1370-frame-size e) +es-ch-adc+) #xFFFF) 1)))
           (pos (aref (es1370-byte-pos e) +es-ch-adc+))
           (base (aref (es1370-frame-addr e) +es-ch-adc+)))
      (declare (type u32 fmt step bsize pos) (type u64 base))
      (dotimes (k step) (es1370-dma-write8 e (+ base (mod (+ pos k) bsize)) 0))
      (let ((npos (mod (+ pos step) bsize)))
        (declare (type u32 npos))
        (setf (aref (es1370-byte-pos e) +es-ch-adc+) npos
              (aref (es1370-frame-size e) +es-ch-adc+)
              (dpb (logand (ash npos -2) #xFFFF) (byte 16 16) (aref (es1370-frame-size e) +es-ch-adc+))))
      (es-ch-tick-scount e +es-ch-adc+)))
  nil)

(defun es1370-step (e frames)
  "Advance active ES1370 DAC1, DAC2, and ADC DMA channels by FRAMES frames."
  (declare (type es1370 e) (type u32 frames))
  (dotimes (f frames)
    (declare (ignore f))
    (let* ((l1 (es-fetch-dac e +es-ch-dac1+ 0))
           (r1 (es-fetch-dac e +es-ch-dac1+ 1))
           (l2 (es-fetch-dac e +es-ch-dac2+ 0))
           (r2 (es-fetch-dac e +es-ch-dac2+ 1))
           (ol (aud-sat16 (+ l1 l2)))
           (or-s (aud-sat16 (+ r1 r2))))
      (declare (type s32 l1 r1 l2 r2 ol or-s))
      (setf (es1370-last-l e) ol (es1370-last-r e) or-s
            (es1370-frames-played e) (+ (es1370-frames-played e) 1))
      (es1370-sample-out e ol or-s))
    (es-step-adc e))
  nil)

;;; ---- Declarative 64-byte PCI I/O Register Map ([ES1370]) ------------------------------------

(defdevice es1370 :size #x40 :width 32 :order :le :lanes t :state (es1370 e :declared t)
  :rest 0)

(defdevreg es1370 control #x00 :place (es1370-control e))
(defdevreg es1370 status  #x04 :place (es1370-status e) :access :ro)
(defdevreg es1370 uart    #x08 :access :ro
  :read (logior (logand (es1370-uart-data e) #xFF)
                (ash #x02 8)              ; UART_STATUS: TXRDY=1
                (ash (logand (es1370-uart-res e) #xFF) 16))
  :write ((when (/= (logand mask #x000000FF) 0) (setf (es1370-uart-data e) (logand v #xFF)))
          (when (/= (logand mask #x0000FF00) 0) (setf (es1370-uart-ctrl e) (ldb (byte 8 8) v)))
          (when (/= (logand mask #x00FF0000) 0) (setf (es1370-uart-res e) (ldb (byte 8 16) v)))))
(defdevreg es1370 mempage #x0C :place (es1370-mempage e) :keep #xF)
(defdevreg es1370 codec   #x10 :access :wo
  :write ((es-codec-write e v)))
(defdevreg es1370 sctrl   #x20 :place (es1370-sctrl e)
  :write ((unless (logbitp 8 (es1370-sctrl e))
            (setf (es1370-status e) (logand (es1370-status e) (lognot +stat-dac1+))))
          (unless (logbitp 9 (es1370-sctrl e))
            (setf (es1370-status e) (logand (es1370-status e) (lognot +stat-dac2+))))
          (unless (logbitp 10 (es1370-sctrl e))
            (setf (es1370-status e) (logand (es1370-status e) (lognot +stat-adc+))))
          (es-irq-update e)))
(defdevreg es1370 scount (#x24 :count 3 :stride 4) :place (aref (es1370-scount e) i) :access :ro
  :write ((let ((cnt (logand v #xFFFF)))
            (declare (type u32 cnt))
            (setf (aref (es1370-scount e) i) (logior cnt (ash cnt 16))))))
(defdevreg es1370 frame (#x30 :count 4 :stride 4) :access :ro
  :read (es-frame-read e i)
  :write ((es-frame-write e i v mask)))

(define-device-access es1370 :read es1370-read :write es1370-write
  :parts (es1370-read-part es1370-write-part))

(defun es1370-reset (e)
  "Full power-on reset of the Ensoniq AudioPCI ES1370 sound card."
  (declare (type es1370 e))
  (dev-reset e)
  (setf (es1370-control e) 0 (es1370-status e) 0 (es1370-uart-data e) 0 (es1370-uart-ctrl e) 0
        (es1370-uart-res e) 0 (es1370-mempage e) 0 (es1370-sctrl e) 0
        (es1370-last-l e) 0 (es1370-last-r e) 0 (es1370-frames-played e) 0)
  (dotimes (i 3)
    (setf (aref (es1370-scount e) i) 0 (aref (es1370-frame-addr e) i) 0
          (aref (es1370-frame-size e) i) 0 (aref (es1370-byte-pos e) i) 0))
  (dotimes (i 64) (setf (aref (es1370-pages e) i) 0))
  (dotimes (i 32) (setf (aref (es1370-codec e) i) 0))
  (es-irq-update e))
