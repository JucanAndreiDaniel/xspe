;;;; pl110.lisp - ARM PrimeCell PL110 / PL111 Color LCD Controller over dev.video.fb.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PL110] (ARM DDI 0161E) and [PL111] (ARM DDI 0293C):
;;;;   000h  LCDTiming0  Horizontal axis (PPL bits 7:2 -> width = 16 * (PPL + 1))
;;;;   004h  LCDTiming1  Vertical axis (LPP bits 9:0 -> height = LPP + 1)
;;;;   008h  LCDTiming2  Clock and signal polarity
;;;;   00Ch  LCDTiming3  Line end control
;;;;   010h  LCDUPBASE   Upper panel framebuffer base address
;;;;   014h  LCDLPBASE   Lower panel framebuffer base address
;;;;   018h  LCDIMSC (PL110) / LCDControl (PL111)
;;;;   01Ch  LCDControl (PL110) / LCDIMSC (PL111)
;;;;   020h  LCDRIS      Raw interrupt status (FUF 1, LNBU 2, VComp 3, MBERROR 4)
;;;;   024h  LCDMIS      Masked interrupt status (RIS & IMSC)
;;;;   028h  LCDICR      Interrupt clear (W1C into RIS)
;;;;   02Ch  LCDUPCURR   Upper panel current address (RO)
;;;;   030h  LCDLPCURR   Lower panel current address (RO)
;;;;   200h..3FCh        256-entry palette RAM (128 x 32-bit words, two 16-bit entries each)
;;;;   FE0h..FECh        PeriphID0..3 (10h/11h, 11h, 04h, 00h)
;;;;   FF0h..FFCh        PCellID0..3  (0Dh, F0h, 05h, B1h)

(in-package :dev.video.pl110)

(defconstant +pl110-variant+ 0)
(defconstant +pl111-variant+ 1)

;; Interrupt bits ([PL110] 3.3.9, [PL111] 3.3.9)
(defconstant +pl110-int-fuf+ #x02)
(defconstant +pl110-int-lnbu+ #x04)
(defconstant +pl110-int-vcomp+ #x08)
(defconstant +pl110-int-mberr+ #x10)

(defstruct (pl110 (:include fb))
  (variant +pl111-variant+ :type u32)       ; 0=PL110 (IMSC@18h, CTRL@1Ch), 1=PL111 (CTRL@18h, IMSC@1Ch)
  ;; Declared register backing slots
  (timing0 0 :type u32)
  (timing1 0 :type u32)
  (timing2 0 :type u32)
  (timing3 0 :type u32)
  (upbase 0 :type u32)
  (lpbase 0 :type u32)
  (control 0 :type u32)
  (imsc 0 :type u32)
  (ris 0 :type u32)
  (palette (make-array 128 :element-type 'u32 :initial-element 0) :type (simple-array u32 (128))))

(defun pl110-set-variant (d variant)
  "Select controller variant: +PL110-VARIANT+ (0) or +PL111-VARIANT+ (1)."
  (declare (type pl110 d) (type u32 variant))
  (setf (pl110-variant d) (if (= variant +pl110-variant+) +pl110-variant+ +pl111-variant+))
  nil)

(defun pl110-update-irq (d)
  (declare (type pl110 d))
  (setf (dev-irq d) (if (/= (logand (pl110-ris d) (pl110-imsc d)) 0) 1 0))
  nil)

(defun pl110-sync-fb (d)
  "Decode LCDTiming0/1, LCDUPBASE, and LCDControl into DEV.VIDEO.FB scanout fields."
  (declare (type pl110 d))
  (let* ((w (* 16 (+ (ldb (byte 6 2) (pl110-timing0 d)) 1)))
         (h (+ (ldb (byte 10 0) (pl110-timing1 d)) 1))
         (ctrl (pl110-control d))
         (en (if (and (logbitp 0 ctrl) (logbitp 11 ctrl)) 1 0))
         (bpp-code (ldb (byte 3 1) ctrl))
         (bgr (logbitp 8 ctrl))
         ;; [PL110]/[PL111] Table 2-5: BGR=0 places Red in LSB (BGR565/BGR555/ABGR8888); BGR=1 swaps R and B
         (fmt (cond ((= bpp-code 4) (if bgr +fb-rgb555+ +fb-bgr555+))       ; 16bpp 1:5:5:5
                    ((= bpp-code 5) (if bgr +fb-argb8888+ +fb-abgr8888+))   ; 24bpp unpacked in 32-bit word
                    ((= bpp-code 6) (if bgr +fb-rgb565+ +fb-bgr565+))       ; 16bpp 5:6:5 (PL111)
                    (t 0)))
         (stride (cond ((= bpp-code 0) (ash w -3))
                       ((= bpp-code 1) (ash w -2))
                       ((= bpp-code 2) (ash w -1))
                       ((= bpp-code 3) w)
                       ((= bpp-code 5) (* w 4))
                       (t (* w 2)))))
    (declare (type u32 w h ctrl en bpp-code fmt stride))
    (setf (fb-addr d) (logand (pl110-upbase d) #xFFFFFFF8)
          (fb-width d) w
          (fb-height d) h
          (fb-stride d) stride
          (fb-format d) fmt
          (fb-enabled d) en))
  nil)

(defun pl110-palette-entry (d idx)
  "Return 16-bit palette entry IDX (0..255): 5:5:5 RGB + intensity bit."
  (declare (type pl110 d) (type u32 idx))
  (let* ((i (logand idx #xFF))
         (w (aref (pl110-palette d) (ash i -1))))
    (declare (type u32 i w))
    (if (logbitp 0 i) (ldb (byte 16 16) w) (ldb (byte 16 0) w))))

(defun pl110-vblank (d)
  "Latch vertical compare / next-base-update interrupt flags and advance frame counter."
  (declare (type pl110 d))
  (when (= (fb-enabled d) 1)
    (setf (fb-frames d) (+ (fb-frames d) 1)
          (pl110-ris d) (logior (pl110-ris d) +pl110-int-lnbu+ +pl110-int-vcomp+))
    (pl110-update-irq d))
  nil)

(defun pl110-periph-id (d idx)
  (declare (type pl110 d) (type u32 idx))
  (case idx
    (0 (if (= (pl110-variant d) +pl110-variant+) #x10 #x11))
    (1 #x11)
    (2 #x04)
    (t #x00)))

(defun pl110-pcell-id (idx)
  (declare (type u32 idx))
  (case idx (0 #x0D) (1 #xF0) (2 #x05) (t #xB1)))

(defdevice pl110 :size #x1000 :width 32 :order :le :lanes t :state (pl110 d :declared t) :rest 0)

(defdevreg pl110 timing0   #x000 :write ((pl110-sync-fb d)))
(defdevreg pl110 timing1   #x004 :write ((pl110-sync-fb d)))
(defdevreg pl110 timing2   #x008)
(defdevreg pl110 timing3   #x00C :keep #x0001007F)
(defdevreg pl110 upbase    #x010 :keep #xFFFFFFF8 :write ((pl110-sync-fb d)))
(defdevreg pl110 lpbase    #x014 :keep #xFFFFFFF8)
;; Offset 018h: IMSC on PL110, Control on PL111
(defdevreg pl110 imsc110   #x018 :when (= (pl110-variant d) +pl110-variant+)
  :place (pl110-imsc d) :keep #x1E :write ((pl110-update-irq d)))
(defdevreg pl110 ctrl111   #x018 :when (= (pl110-variant d) +pl111-variant+)
  :place (pl110-control d) :keep #x0001FFFF :write ((pl110-sync-fb d)))
;; Offset 01Ch: Control on PL110, IMSC on PL111
(defdevreg pl110 ctrl110   #x01C :when (= (pl110-variant d) +pl110-variant+)
  :place (pl110-control d) :keep #x0001FFFF :write ((pl110-sync-fb d)))
(defdevreg pl110 imsc111   #x01C :when (= (pl110-variant d) +pl111-variant+)
  :place (pl110-imsc d) :keep #x1E :write ((pl110-update-irq d)))
(defdevreg pl110 ris       #x020 :access :ro)
(defdevreg pl110 mis       #x024 :access :ro :read (logand (pl110-ris d) (pl110-imsc d)))
(defdevreg pl110 icr       #x028 :access :wo :keep 0
  :write ((setf (pl110-ris d) (logand (pl110-ris d) (logxor #x1E (logand written #x1E))))
          (pl110-update-irq d)))
(defdevreg pl110 upcurr    #x02C :access :ro :read (pl110-upbase d))
(defdevreg pl110 lpcurr    #x030 :access :ro :read (pl110-lpbase d))
(defdevreg pl110 palette   (#x200 :count 128 :stride 4))
(defdevreg pl110 periph-id (#xFE0 :count 4 :stride 4) :access :ro :read (pl110-periph-id d i))
(defdevreg pl110 pcell-id  (#xFF0 :count 4 :stride 4) :access :ro :read (pl110-pcell-id i))

(define-device-access pl110)

(defun pl110-reset (d)
  (declare (type pl110 d))
  (dev-reset d)
  (pl110-registers-reset d)
  (setf (pl110-control d) 0 (pl110-imsc d) 0 (pl110-ris d) 0
        (fb-addr d) 0 (fb-width d) 0 (fb-height d) 0 (fb-stride d) 0
        (fb-format d) 0 (fb-enabled d) 0 (fb-frames d) 0)
  (pl110-update-irq d)
  nil)
