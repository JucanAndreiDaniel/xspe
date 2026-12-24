;;;; dc.lisp - Tegra's display controller (DC): windows A-D on assembly and active registers, scanned out each frame.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A scanout (src/dev/video/fb) with Tegra's registers, as [HEKATE]
;;;; bdk/display/di.h and di.c use them (the T210 TRM "Display Controller"
;;;; was read only for its sync points, [T210TRM] 24.5.6 and 24.6: the rest
;;;; *unverified* beyond that use). Registers are numbered
;;;; by word (byte offset / 4):
;;;;
;;;;   032h DISPLAY_COMMAND: the mode (6:5): stop, continuous (C_DISPLAY),
;;;;        on demand (NC_DISPLAY)
;;;;   037h INT_STATUS (write one to clear): FRAME_END (1), V_BLANK (2), set
;;;;        at each frame whatever the mask (a driver polls them)
;;;;   039h INT_ENABLE: the bits that raise the interrupt line
;;;;   041h STATE_CONTROL: GENERAL_ACT_REQ (0), WIN_A-D_ACT_REQ (1-4): a
;;;;        window's assembly registers become its active ones; the
;;;;        requests clear themselves (here at once, not at the next frame)
;;;;   042h DISPLAY_WINDOW_HEADER: the windows (A-D, bits 4-7) that the
;;;;        window registers 700h-8FFh write to and (the first) read from
;;;;   700h WIN_OPTIONS: WIN_ENABLE (30); 703h COLOR_DEPTH; 705h SIZE: V
;;;;        (28:16), H (12:0); 70Ah LINE_STRIDE (15:0); 800h
;;;;        WINBUF_START_ADDR; 806h, 808h WINBUF_ADDR_H_OFFSET, _V_OFFSET
;;;;
;;;; The first enabled active window (A-D) supplies the scanout surface
;;;; (UNVERIFIED vs multi-window alpha blending on T210): while the display
;;;; runs and a window is enabled, its active registers give the surface. Its depths:
;;;; B8G8R8A8 (0Ch) is the word A:R:G:B (bytes B, G, R, A), R8G8B8A8 (0Dh)
;;;; A:B:G:R, B5G6R5 (06h) 5:6:5 (the component order is [HEKATE]'s
;;;; framebuffer's: *unverified* against the TRM); any other depth shows
;;;; nothing, refused once. The machine ends each frame (TDC-FRAME).
;;;;
;;;; DC_CMD_GENERAL_INCR_SYNCPT (000h; [T210TRM] 24.6.1): INDX (7:0) is
;;;; returned to host1x when COND (15:8) is met ([T210TRM] 24.5.6, the
;;;; GENERAL client): 0 IMMEDIATE, 1 OP_DONE and 2 RD_DONE ("same as
;;;; IMMEDIATE") at once; 3 REG_WR_SAFE when all earlier GENERAL
;;;; activations have happened, and 4 HSPI when the HSPI registers are safe
;;;; to program: here at once, because an activation completes at once
;;;; and no HSPI transfer is described; 5 FRAME_DONE at the next frame's
;;;; end; 7 FRAME_START at the next frame's start, which is the same time
;;;; here (the machine's frame has no blanking; the maintainer chose this,
;;;; *(unverified)*); both wait while the display is stopped. 6 VPULSE3
;;;; (the next V pulse 3 edge: the frame's line timing is not described)
;;;; and 8-31 (COND_8 ... COND_31, no meaning given) are refused. The
;;;; waiting increments are a FIFO ([T210TRM] 24.6.2: a full FIFO stalls
;;;; the host interface, or with NO_STALL drops the method and sets
;;;; INCR_SYNCPT_ERROR's bit); its depth is not in the TRM: past 16
;;;; waiting increments a write is refused.
;;;;
;;;; The DC is a client of the MC's SMMU (its ASID register MC_SMMU_DC_ASID,
;;;; 240h: [AMS] tegra_mc.hpp; Horizon's kernel attaches DeviceName_Dc to
;;;; it, kern_k_device_page_table.cpp): WINBUF_START_ADDR is a device
;;;; address while the SMMU translates the client. As the hardware does,
;;;; each fetch of a pixel (TDC-FETCH) goes through the SMMU's tables as
;;;; they are at that time. The maintainer chose: describe the fetch, and
;;;; let the transpiler derive the cheap form (a translation per 4 KiB
;;;; page, not per pixel): TMC-TRANSLATE is DEFINE-PAGED (mc.lisp), so a
;;;; loop of fetches that stores nothing (TDC-HASH, the machine's picture)
;;;; translates each page once (docs/ctil.md, "Calls once for each page").

(in-package :dev.soc.tegra)

(defconstant +dc-win-words+ #x200)       ; registers 700h-8FFh of a window

(defstruct (tegra-dc (:include fb) (:conc-name tdc-))
  (asm (make-array (* 4 #x200) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (2048)))       ; each window's assembly registers
  (act (make-array (* 4 #x200) :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (2048)))       ; and its active ones
  (spt (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))         ; the GENERAL increments that wait for a frame: INDX
  (spt-n 0 :type (unsigned-byte 32)))                    ; how many wait

(defmacro tdc-r (d n) `(dev-reg ,d (* 4 ,n)))

(defun tdc-first-window (d)
  "the first window the header selects, 0 (A) when none"
  (declare (type tegra-dc d))
  (let ((h (ldb (byte 4 4) (tdc-r d #x42))))
    (cond ((logbitp 0 h) 0) ((logbitp 1 h) 1) ((logbitp 2 h) 2) ((logbitp 3 h) 3) (t 0))))

(defun tdc-active (d w n)
  "window W's active register N"
  (declare (type tegra-dc d) (type u32 w n))
  (aref (tdc-act d) (+ (* w +dc-win-words+) (- n #x700))))

(defun tdc-depth-format (depth)
  (declare (type u32 depth))
  (cond ((= depth #x0C) +fb-argb8888+)
        ((= depth #x0D) +fb-abgr8888+)
        ((= depth #x06) +fb-rgb565+)
        (t 0)))

(defun tdc-scanout-window (d)
  "first active window 0..3 with WIN_ENABLE (bit 30) set, or 0 if none"
  (declare (type tegra-dc d))
  (cond ((logbitp 30 (tdc-active d 0 #x700)) 0)
        ((logbitp 30 (tdc-active d 1 #x700)) 1)
        ((logbitp 30 (tdc-active d 2 #x700)) 2)
        ((logbitp 30 (tdc-active d 3 #x700)) 3)
        (t 0)))

(defun tdc-scanout (d)
  "the surface from the first enabled active window (A-D)"
  (declare (type tegra-dc d))
  (let* ((w (tdc-scanout-window d))
         (opts (tdc-active d w #x700))
         (size (tdc-active d w #x705))
         (stride (ldb (byte 16 0) (tdc-active d w #x70A)))
         (depth (ldb (byte 7 0) (tdc-active d w #x703)))
         (fmt (tdc-depth-format depth)))
    (when (and (= fmt 0) (logbitp 30 opts))
      (dev-refuse d 0 "tegra dc: a colour depth other than B8G8R8A8, R8G8B8A8, B5G6R5 is not shown"))
    (setf (fb-addr d) (+ (tdc-active d w #x800) (tdc-active d w #x806) (* stride (tdc-active d w #x808)))
          (fb-width d) (ldb (byte 13 0) size)
          (fb-height d) (ldb (byte 13 16) size)
          (fb-stride d) stride
          (fb-format d) fmt
          ;; C_DISPLAY (1) or NC_DISPLAY (2) enables scanout ([T210TRM] 24.6; NC one-shot UNVERIFIED)
          (fb-enabled d) (if (and (logbitp 30 opts) (/= (ldb (byte 2 5) (tdc-r d #x32)) 0)) 1 0)))
  nil)

(defun tdc-reset (d)
  (declare (type tegra-dc d))
  (dev-reset d)
  (dotimes (i (* 4 +dc-win-words+)) (setf (aref (tdc-asm d) i) 0 (aref (tdc-act d) i) 0))
  (dotimes (i 16) (setf (aref (tdc-spt d) i) 0))
  (setf (tdc-spt-n d) 0 (fb-frames d) 0 (fb-enabled d) 0)
  (tdc-scanout d))

(defun tdc-update-irq (d)
  (declare (type tegra-dc d))
  (setf (dev-irq d) (if (/= 0 (logand (tdc-r d #x37) (tdc-r d #x39))) 1 0))
  nil)

;;; ---- the registers -----------------------------------------------------------------------
;;; A window's registers, words 700h-8FFh, are those of the windows that the header selects; the words A00h-FFFh
;;; show windows A, B and C directly (UNVERIFIED), of each 200h words the ones from 180h (700h on) and 1C0h (800h on)

(defun tdc-window-word (d k)
  "window register word K (windows of +DC-WIN-WORDS+ each) as CMD_STATE_ACCESS reads it: active with
   READ_MUX_ACTIVE_MODE (bit 1), else assembly"
  (declare (type tegra-dc d) (type u32 k))
  (if (= (logand (tdc-r d #x40) 2) 2) (aref (tdc-act d) k) (aref (tdc-asm d) k)))

(defun tdc-window-write (d k v mask)
  "assembly register word K written"
  (declare (type tegra-dc d) (type u32 k v mask))
  (setf (aref (tdc-asm d) k) (dev-merge (aref (tdc-asm d) k) v mask))
  nil)

(defun tdc-selected-write (d i v mask)
  "window register I written through the header: every window that it selects"
  (declare (type tegra-dc d) (type u32 i v mask))
  (let ((h (ldb (byte 4 4) (tdc-r d #x42))))
    (dotimes (w 4)
      (when (logbitp w h) (tdc-window-write d (+ (* w +dc-win-words+) i) v mask))))
  nil)

(defun tdc-syncpt-soft-reset (d)
  "SYNCPT_SOFT_RESET: the waiting increments are dropped (UNVERIFIED)"
  (declare (type tegra-dc d))
  (setf (tdc-spt-n d) 0)
  (dotimes (i 16) (setf (aref (tdc-spt d) i) 0))
  nil)

(defun tdc-state-control (d w)
  "CMD_STATE_CONTROL written: the activation requests of W's windows taken at once, and the surface seen again"
  (declare (type tegra-dc d) (type u32 w))
  (dotimes (k 4)
    (when (logbitp (+ k 1) w)
      (dotimes (i +dc-win-words+)
        (setf (aref (tdc-act d) (+ (* k +dc-win-words+) i)) (aref (tdc-asm d) (+ (* k +dc-win-words+) i))))))
  ;; the requests read 0, the update bits stay
  (setf (tdc-r d #x41) (logand w (lognot #x9F)))
  (tdc-scanout d))

(defun tdc-scanout-changed (d)
  (declare (type tegra-dc d))
  (tdc-scanout d)
  (tdc-update-irq d))

;; the other offsets are kept and no more (DEV-REG)
(defdevice tdc :size #x40000 :width 32 :lanes t :state (tegra-dc d :declared t)
  :rest (dev-read d off)
  :rest-write ((dev-store d off v mask)))

(defdevreg tdc general-syncpt-cntrl #x04 :place (tdc-r d #x01) :keep #xFFFFFFFE
  :write ((when (logbitp 0 written) (tdc-syncpt-soft-reset d))))
(defdevreg tdc general-syncpt-error #x08 :place (tdc-r d #x02) :fields ((latched 0 32 :w1c)))
(defdevreg tdc win-a-syncpt-error   #x28 :place (tdc-r d #x0A) :fields ((latched 0 32 :w1c)))
(defdevreg tdc win-b-syncpt-error   #x48 :place (tdc-r d #x12) :fields ((latched 0 32 :w1c)))
(defdevreg tdc win-c-syncpt-error   #x68 :place (tdc-r d #x1A) :fields ((latched 0 32 :w1c)))
(defdevreg tdc display-command      #xC8 :place (tdc-r d #x32) :write ((tdc-scanout-changed d)))
(defdevreg tdc int-status           #xDC :place (tdc-r d #x37) :fields ((latched 0 32 :w1c))
  :write ((tdc-update-irq d)))
(defdevreg tdc int-enable           #xE4 :place (tdc-r d #x39) :write ((tdc-scanout-changed d)))
(defdevreg tdc state-control        #x104 :keep 0 :read (tdc-r d #x41) :write ((tdc-state-control d written)))
(defdevreg tdc window               (#x1C00 :count 512) :keep 0
  :read (tdc-window-word d (+ (* (tdc-first-window d) +dc-win-words+) i))
  :write ((tdc-selected-write d i written mask)))
(defdevreg tdc direct-options       (#x2E00 :count (26 3) :stride (4 #x800)) :keep 0
  :read (tdc-window-word d (+ (* i1 +dc-win-words+) i0))
  :write ((tdc-window-write d (+ (* i1 +dc-win-words+) i0) written mask)))
(defdevreg tdc direct-surface       (#x2F00 :count (58 3) :stride (4 #x800)) :keep 0
  :read (tdc-window-word d (+ (* i1 +dc-win-words+) #x100 i0))
  :write ((tdc-window-write d (+ (* i1 +dc-win-words+) #x100 i0) written mask)))

(define-device-access tdc :read tdc-read :write tdc-write)

(defun tdc-frame (d)
  "a frame's end: counted while the display runs, FRAME_END and V_BLANK latched; NC_DISPLAY stops after one frame (UNVERIFIED)"
  (declare (type tegra-dc d))
  (let ((mode (ldb (byte 2 5) (tdc-r d #x32))))
    (when (/= mode 0)
      (setf (fb-frames d) (+ (fb-frames d) 1))
      (setf (tdc-r d #x37) (logior (tdc-r d #x37) #x6))
      (when (= mode 2)
        (setf (tdc-r d #x32) (logand (tdc-r d #x32) (lognot #x60)))
        (tdc-scanout d))
      (tdc-update-irq d)))
  nil)

(defconstant +dc-no-syncpt+ #x100)

(defun tdc-general-syncpt (d v)
  "a write V of DC_CMD_GENERAL_INCR_SYNCPT: the sync point to increment now, or +DC-NO-SYNCPT+ when it waits for
   a frame or its condition is refused (UNVERIFIED: VPULSE3 mid-frame line timing is approximated at frame boundary)"
  (declare (type tegra-dc d) (type u32 v))
  (let ((c (ldb (byte 8 8) v)) (i (ldb (byte 8 0) v)))
    (cond ((<= c 4) i)
          ((or (= c 5) (= c 6) (= c 7))
           (if (< (tdc-spt-n d) 16)
               (progn (setf (aref (tdc-spt d) (tdc-spt-n d)) i (tdc-spt-n d) (+ (tdc-spt-n d) 1)) +dc-no-syncpt+)
               (progn (dev-refuse d 2 "tegra dc: more than 16 GENERAL_INCR_SYNCPT increments wait for a frame:"
                                  " the FIFO's depth is not in the TRM (no increment)")
                      +dc-no-syncpt+)))
          (t (dev-refuse d 1 "tegra dc: GENERAL_INCR_SYNCPT condition " (udec c)
                         " refused: the TRM gives it no meaning (no increment)")
             +dc-no-syncpt+))))

(defun tdc-frame-syncpt (d k)
  "the Kth increment that waits for a frame (FRAME_DONE, VPULSE3, FRAME_START); call it for K below TDC-SPT-N at a
   frame while the display runs, then TDC-FRAME-SYNCPT-DONE"
  (declare (type tegra-dc d) (type u32 k))
  (aref (tdc-spt d) k))

(defun tdc-frame-syncpt-done (d)
  (declare (type tegra-dc d))
  (setf (tdc-spt-n d) 0)
  nil)

(defconstant +dc-asid-reg+ #x240)         ; MC_SMMU_DC_ASID

(defun tdc-fetch (d m off)
  "the pixel at byte OFF of window A's surface, as the DC fetches it: the device address through the SMMU of M
   (the DC's client), the pixel as A:R:G:B"
  (declare (type tegra-dc d) (type tegra-mc m) (type u64 off))
  (fb-rgba (fb-format d) (tmc-translate m +dc-asid-reg+ (+ (fb-addr d) off))))

(defun tdc-hash (d m)
  "FB-HASH of the surface as the DC fetches it (TDC-FETCH); 0 when nothing is shown"
  (declare (type tegra-dc d) (type tegra-mc m))
  (if (not (fb-shown-p d))
      0
      (let ((h #x811C9DC5) (bpp (fb-bpp (fb-format d))))
        (declare (type u32 h))
        (dotimes (y (fb-height d))
          (dotimes (x (fb-width d))
            (setq h (fb-hash-pixel h (tdc-fetch d m (+ (* y (fb-stride d)) (* x bpp)))))))
        h)))
