;;;; i8237.lisp - Intel 8237A 4-channel programmable DMA controller with page registers and cascade mode.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [8237A] (Intel 8237A High Performance Programmable DMA Controller Datasheet):
;;;;   00h,02h,04h,06h  Base & Current Address ch 0..3 (16-bit via byte pointer flip-flop)
;;;;   01h,03h,05h,07h  Base & Current Word Count ch 0..3 (transfers - 1, via flip-flop)
;;;;   08h (R)          Status Register (TC bits 3:0 cleared on read; REQ bits 7:4)
;;;;   08h (W)          Command Register (M2M 0, Ch0 Hold 1, Disable 2, Comp 3, Rot 4, ExtW 5, DREQ 6, DACK 7)
;;;;   09h (W)          Request Register (ch 1:0, set/reset bit 2)
;;;;   0Ah (W)          Write Single Mask Bit (ch 1:0, mask bit 2)
;;;;   0Bh (W)          Mode Register (ch 1:0, xfer 3:2, autoinit 4, dec 5, mode 7:6)
;;;;   0Ch (W)          Clear Byte Pointer Flip-Flop
;;;;   0Dh (R)          Temporary Register (last byte of M2M transfer)
;;;;   0Dh (W)          Master Clear (clears Command, Status, Request, Temp, Flip-Flop; sets all Mask bits)
;;;;   0Eh (W)          Clear Mask Register (clears all 4 Mask bits)
;;;;   0Fh (RW)         Read/Write All Mask Register Bits (bits 3:0; readback per Intel ICH/PIIX extension)
;;;;
;;;; A single-chip reusable controller: boards may instantiate one 8237A (8-bit)
;;;; or cascade a master (word-mode=1, ch 0 in cascade mode) and slave (word-mode=0).
;;;; External 8-bit page registers (address bits 23:16; 23:17 for 16-bit word mode)
;;;; are held per channel via I8237-SET-PAGE / I8237-GET-PAGE.

(in-package :dev.io.i8237)

;; Transfer step return flags
(defconstant +i8237-tc+ #x10000)
(defconstant +i8237-none+ #x80000000)

;; Mode register bits 7:6
(defconstant +i8237-mode-demand+ 0)
(defconstant +i8237-mode-single+ 1)
(defconstant +i8237-mode-block+ 2)
(defconstant +i8237-mode-cascade+ 3)

;; Mode register transfer type bits 3:2
(defconstant +i8237-xfer-verify+ 0)
(defconstant +i8237-xfer-write+ 1)          ; peripheral -> memory
(defconstant +i8237-xfer-read+ 2)           ; memory -> peripheral

(defmacro dma4-arr (type init)
  `(make-array 4 :element-type ',type :initial-element ,init))

(defstruct (i8237 (:include dev))
  ;; Per-channel 16-bit base/current address and count, mode byte, and external 8-bit page
  (base-addr (dma4-arr u16 0) :type (simple-array u16 (4)))
  (cur-addr (dma4-arr u16 0) :type (simple-array u16 (4)))
  (base-cnt (dma4-arr u16 0) :type (simple-array u16 (4)))
  (cur-cnt (dma4-arr u16 0) :type (simple-array u16 (4)))
  (ch-mode (dma4-arr u8 0) :type (simple-array u8 (4)))
  (page (dma4-arr u8 0) :type (simple-array u8 (4)))
  ;; Controller registers
  (command 0 :type u8)
  (status 0 :type u8)                       ; TC bits 3:0, DREQ/SWREQ bits 7:4
  (sw-req 0 :type u8)                       ; software request bits 3:0
  (dreq 0 :type u8)                         ; hardware DREQ bits 3:0
  (amask #x0F :type u8)                     ; mask bits 3:0
  (flip 0 :type u8)                         ; 0=low byte, 1=high byte
  (temp 0 :type u8)                         ; temporary register
  (word-mode 0 :type u8))                   ; 0=8-bit byte transfers, 1=16-bit word transfers

(defun i8237-set-word-mode (d word-mode)
  (declare (type i8237 d) (type u32 word-mode))
  (setf (i8237-word-mode d) (if (/= word-mode 0) 1 0))
  nil)

(defun i8237-set-page (d ch page)
  (declare (type i8237 d) (type u32 ch page))
  (setf (aref (i8237-page d) (logand ch 3)) (logand page #xFF))
  nil)

(defun i8237-get-page (d ch)
  (declare (type i8237 d) (type u32 ch))
  (aref (i8237-page d) (logand ch 3)))

(defun i8237-set-dreq (d ch level)
  (declare (type i8237 d) (type u32 ch level))
  (let ((bit (ash 1 (logand ch 3))))
    (declare (type u32 bit))
    (setf (i8237-dreq d)
          (if (/= level 0) (logior (i8237-dreq d) bit) (logand (i8237-dreq d) (logxor #x0F bit)))))
  nil)

(defun i8237-flip-next (d)
  (declare (type i8237 d))
  (let ((f (i8237-flip d)))
    (declare (type u8 f))
    (setf (i8237-flip d) (logxor f 1))
    f))

(defun i8237-half-read (d val)
  (declare (type i8237 d) (type u32 val))
  (if (= (i8237-flip-next d) 1) (ldb (byte 8 8) val) (ldb (byte 8 0) val)))

(defun i8237-half-write (d old v)
  (declare (type i8237 d) (type u32 old v))
  (if (= (i8237-flip-next d) 1)
      (wrap 16 (dpb v (byte 8 8) old))
      (wrap 16 (dpb v (byte 8 0) old))))

(defun i8237-status-read (d)
  (declare (type i8237 d))
  (let* ((tc (logand (i8237-status d) #x0F))
         (req (logand (logior (i8237-dreq d) (i8237-sw-req d)) #x0F))
         (res (logior tc (ash req 4))))
    (declare (type u32 tc req res))
    (setf (i8237-status d) 0)
    res))

(defun i8237-master-clear (d)
  "Master clear ([8237A]): clears Command, Status, Request, Temp, Flip-Flop; masks all 4 channels."
  (declare (type i8237 d))
  (setf (i8237-command d) 0 (i8237-status d) 0 (i8237-sw-req d) 0
        (i8237-temp d) 0 (i8237-flip d) 0 (i8237-amask d) #x0F)
  nil)

(defun i8237-phys-addr (d ch)
  "Current 24-bit physical address for channel CH (page + 16-bit counter, shifted in word mode)."
  (declare (type i8237 d) (type u32 ch))
  (let* ((c (logand ch 3))
         (pg (aref (i8237-page d) c))
         (a (aref (i8237-cur-addr d) c)))
    (declare (type u32 c pg a))
    (if (= (i8237-word-mode d) 1)
        (logior (ash (logand pg #xFE) 16) (ash a 1))
        (logior (ash pg 16) a))))

(defun i8237-cur-count (d ch)
  (declare (type i8237 d) (type u32 ch))
  (aref (i8237-cur-cnt d) (logand ch 3)))

(defun i8237-masked-p (d ch)
  "1 when channel CH is masked or the controller is disabled (Command bit 2)."
  (declare (type i8237 d) (type u32 ch))
  (if (or (logbitp (logand ch 3) (i8237-amask d)) (logbitp 2 (i8237-command d))) 1 0))

(defun i8237-cascade-p (d ch)
  "1 when channel CH is programmed in cascade mode (Mode bits 7:6 = 3) and unmasked/enabled."
  (declare (type i8237 d) (type u32 ch))
  (let ((c (logand ch 3)))
    (declare (type u32 c))
    (if (and (= (i8237-masked-p d c) 0) (= (ldb (byte 2 6) (aref (i8237-ch-mode d) c)) +i8237-mode-cascade+))
        1 0)))

(defun i8237-advance (d ch hold)
  "Advance address (unless HOLD=1) and decrement count -> +I8237-TC+ on terminal count, else 0."
  (declare (type i8237 d) (type u32 ch hold))
  (let* ((c (logand ch 3))
         (m (aref (i8237-ch-mode d) c))
         (cnt (aref (i8237-cur-cnt d) c)))
    (declare (type u32 c m cnt))
    (when (= hold 0)
      (setf (aref (i8237-cur-addr d) c)
            (wrap 16 (if (logbitp 5 m) (- (aref (i8237-cur-addr d) c) 1) (+ (aref (i8237-cur-addr d) c) 1)))))
    (if (= cnt 0)
        (progn
          (setf (i8237-status d) (logior (i8237-status d) (ash 1 c))
                (i8237-sw-req d) (logand (i8237-sw-req d) (logxor #x0F (ash 1 c))))
          (if (logbitp 4 m)                                 ; Auto-initialize
              (setf (aref (i8237-cur-addr d) c) (aref (i8237-base-addr d) c)
                    (aref (i8237-cur-cnt d) c) (aref (i8237-base-cnt d) c))
              (setf (aref (i8237-cur-cnt d) c) #xFFFF
                    (i8237-amask d) (logior (i8237-amask d) (ash 1 c))))
          +i8237-tc+)
        (progn
          (setf (aref (i8237-cur-cnt d) c) (- cnt 1))
          0))))

(defun i8237-usable-p (d ch want-xfer)
  (declare (type i8237 d) (type u32 ch want-xfer))
  (let* ((c (logand ch 3))
         (m (aref (i8237-ch-mode d) c))
         (xfer (ldb (byte 2 2) m)))
    (declare (type u32 c m xfer))
    (and (= (i8237-masked-p d c) 0)
         (/= (ldb (byte 2 6) m) +i8237-mode-cascade+)
         (or (= xfer want-xfer) (= xfer +i8237-xfer-verify+)))))

(defun i8237-step-read (d ch)
  "Single DMA transfer from memory to peripheral on CH -> byte/word + optional +I8237-TC+, or +I8237-NONE+."
  (declare (type i8237 d) (type u32 ch))
  (let ((c (logand ch 3)))
    (declare (type u32 c))
    (if (not (i8237-usable-p d c +i8237-xfer-read+))
        +i8237-none+
        (let* ((pa (i8237-phys-addr d c))
               (xfer (ldb (byte 2 2) (aref (i8237-ch-mode d) c)))
               (v (cond ((= xfer +i8237-xfer-verify+) 0)
                        ((= (i8237-word-mode d) 1)
                         (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                        (t (dev-dma-read8 pa)))))
          (declare (type u32 pa xfer v))
          (logior v (i8237-advance d c 0))))))

(defun i8237-step-write (d ch val)
  "Single DMA transfer from peripheral to memory on CH -> 0 + optional +I8237-TC+, or +I8237-NONE+."
  (declare (type i8237 d) (type u32 ch val))
  (let ((c (logand ch 3)))
    (declare (type u32 c))
    (if (not (i8237-usable-p d c +i8237-xfer-write+))
        +i8237-none+
        (let ((pa (i8237-phys-addr d c))
              (xfer (ldb (byte 2 2) (aref (i8237-ch-mode d) c))))
          (declare (type u32 pa xfer))
          (unless (= xfer +i8237-xfer-verify+)
            (dev-dma-write8 pa (logand val #xFF))
            (when (= (i8237-word-mode d) 1)
              (dev-dma-write8 (+ pa 1) (ldb (byte 8 8) val))))
          (i8237-advance d c 0)))))

(defun i8237-m2m-step (d)
  "Execute one memory-to-memory transfer from ch 0 to ch 1 when Command bit 0 is set -> status or +I8237-NONE+."
  (declare (type i8237 d))
  (if (or (not (logbitp 0 (i8237-command d)))
          (logbitp 2 (i8237-command d))
          (logbitp 0 (i8237-amask d))
          (logbitp 1 (i8237-amask d)))
      +i8237-none+
      (let* ((src (i8237-phys-addr d 0))
             (dst (i8237-phys-addr d 1))
             (b (dev-dma-read8 src))
             (hold (if (logbitp 1 (i8237-command d)) 1 0)))
        (declare (type u32 src dst b hold))
        (setf (i8237-temp d) b)
        (dev-dma-write8 dst b)
        (i8237-advance d 0 hold)
        (i8237-advance d 1 0))))

;;; ---- Declarative register file (00h..0Fh) -------------------------------------------------

(defdevice i8237 :size 16 :width 8 :state (i8237 d :declared t) :rest #xFF)

(defdevreg i8237 addr (#x00 :count 4 :stride 2) :keep 0 :read-acts t
  :read (i8237-half-read d (aref (i8237-cur-addr d) i))
  :write ((let ((a (i8237-half-write d (aref (i8237-base-addr d) i) v)))
            (declare (type u16 a))
            (setf (aref (i8237-base-addr d) i) a (aref (i8237-cur-addr d) i) a))))

(defdevreg i8237 cnt (#x01 :count 4 :stride 2) :keep 0 :read-acts t
  :read (i8237-half-read d (aref (i8237-cur-cnt d) i))
  :write ((let ((n (i8237-half-write d (aref (i8237-base-cnt d) i) v)))
            (declare (type u16 n))
            (setf (aref (i8237-base-cnt d) i) n (aref (i8237-cur-cnt d) i) n))))

(defdevreg i8237 status   #x08 :access :ro :slot t :read (i8237-status-read d) :read-acts t)
(defdevreg i8237 command  #x08 :access :wo)
(defdevreg i8237 req      #x09 :access :wo :keep 0
  :write ((let ((bit (ash 1 (logand v 3))))
            (declare (type u32 bit))
            (setf (i8237-sw-req d)
                  (if (logbitp 2 v) (logior (i8237-sw-req d) bit) (logand (i8237-sw-req d) (logxor #x0F bit)))))))
(defdevreg i8237 smask    #x0A :access :wo :keep 0
  :write ((let ((bit (ash 1 (logand v 3))))
            (declare (type u32 bit))
            (setf (i8237-amask d)
                  (if (logbitp 2 v) (logior (i8237-amask d) bit) (logand (i8237-amask d) (logxor #x0F bit)))))))
(defdevreg i8237 mode     #x0B :access :wo :keep 0
  :write ((setf (aref (i8237-ch-mode d) (logand v 3)) v)))
(defdevreg i8237 clr-ff   #x0C :access :wo :keep 0 :write ((setf (i8237-flip d) 0)))
(defdevreg i8237 temp     #x0D :access :ro)
(defdevreg i8237 mclr     #x0D :access :wo :keep 0 :write ((i8237-master-clear d)))
(defdevreg i8237 clr-mask #x0E :access :wo :keep 0 :write ((setf (i8237-amask d) 0)))
(defdevreg i8237 amask    #x0F :reset #x0F :keep #x0F :ones #xF0)

(define-device-access i8237)

(defun i8237-reset (d)
  (declare (type i8237 d))
  (dev-reset d)
  (i8237-registers-reset d)
  (i8237-master-clear d)
  (setf (i8237-dreq d) 0)
  (dotimes (c 4)
    (setf (aref (i8237-base-addr d) c) 0 (aref (i8237-cur-addr d) c) 0
          (aref (i8237-base-cnt d) c) 0 (aref (i8237-cur-cnt d) c) 0
          (aref (i8237-ch-mode d) c) 0 (aref (i8237-page d) c) 0))
  nil)
