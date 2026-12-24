;;;; latte.lisp - Latte / Hollywood MMIO, tri-core IPC mailboxes and GX2 display controller registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Covers the hardware registers observed by Espresso code and Cafe OS HLE:
;;;;   - 0D800000h (and 0D000000h mirror): Hollywood/Latte system registers:
;;;;       +0x010  LT_TIMER          (free-running 1.898 MHz / timebase-derived counter)
;;;;       +0x030  LT_INTSR_PPC0     +0x034  LT_INTMR_PPC0
;;;;       +0x038  LT_INTSR_PPC1     +0x03C  LT_INTMR_PPC1
;;;;       +0x040  LT_INTSR_PPC2     +0x044  LT_INTMR_PPC2
;;;;       +0x214  HW_VERSION        (#x00000021 Hollywood compatibility revision)
;;;;       +0x400..+0x42C  LT_IPC_PPCMSG0..2 / PPCCTRL0..2 / ARMMSG0..2 / ARMCTRL0..2
;;;;       +0x5A0  LT_CHIPREVID      (#xCAFE0021 Latte silicon revision)
;;;;   - 0C200000h: Latte GPU (R700-derived) display controller & CP ring buffer registers:
;;;;       +0x6100 D1GRPH_ENABLE     +0x6104 D1GRPH_CONTROL
;;;;       +0x6110 D1GRPH_PRIMARY_SURFACE_ADDRESS
;;;;       +0x6120 D1GRPH_PITCH      +0x6134 D1GRPH_X_END    +0x6138 D1GRPH_Y_END
;;;;       +0x6900..+0x6938 D2GRPH_* (GamePad DRC display controller)
;;;;       +0x8000 CP_RB_BASE        +0x8004 CP_RB_CNTL
;;;;       +0x8010 CP_RB_RPTR        +0x8014 CP_RB_WPTR
;;;;       +0x8040 VBL_COUNT         (vertical blank counter)

(in-package :sys.wiiu)

(defconstant +tv-fmt-rgba8888+ 0)       ; big-endian R,G,B,A (#xRRGGBBAA)
(defconstant +tv-fmt-xrgb8888+ 1)       ; big-endian X,R,G,B (#x00RRGGBB)
(defconstant +tv-fmt-rgb565+ 2)         ; big-endian 16-bit R5G6B5

(declaim (type u32 *tv-fb-addr* *tv-fb-w* *tv-fb-h* *tv-fb-stride* *tv-fb-fmt*
               *drc-fb-addr* *drc-fb-w* *drc-fb-h* *drc-fb-stride*
               *cp-rb-base* *cp-rb-cntl* *cp-rb-rptr* *cp-rb-wptr*
               *vbl-count* *vpad-hold*)
         (type u64 *gx2-swap-count* *gx2-flip-count*)
         (type u8 *tv-enabled* *drc-enabled*)
         (type (simple-array (unsigned-byte 32) (3))
               *ipc-ppc-msg* *ipc-ppc-ctrl* *ipc-arm-msg* *ipc-arm-ctrl*
               *lt-intsr* *lt-intmr*))

(defparameter *tv-fb-addr* 0)
(defparameter *tv-fb-w* 640)
(defparameter *tv-fb-h* 360)
(defparameter *tv-fb-stride* 640)
(defparameter *tv-fb-fmt* +tv-fmt-rgba8888+)
(defparameter *tv-enabled* 0)

(defparameter *drc-fb-addr* 0)
(defparameter *drc-fb-w* 854)
(defparameter *drc-fb-h* 480)
(defparameter *drc-fb-stride* 854)
(defparameter *drc-enabled* 0)

(defparameter *cp-rb-base* 0)
(defparameter *cp-rb-cntl* 0)
(defparameter *cp-rb-rptr* 0)
(defparameter *cp-rb-wptr* 0)
(defparameter *vbl-count* 0)
(defparameter *gx2-swap-count* 0)
(defparameter *gx2-flip-count* 0)
(defparameter *vpad-hold* 0)

(defparameter *ipc-ppc-msg* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ipc-ppc-ctrl* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ipc-arm-msg* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ipc-arm-ctrl* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lt-intsr* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lt-intmr* (make-array 3 :element-type '(unsigned-byte 32) :initial-element 0))

(defun latte-reset ()
  (setq *tv-fb-addr* 0 *tv-fb-w* 640 *tv-fb-h* 360 *tv-fb-stride* 640
        *tv-fb-fmt* +tv-fmt-rgba8888+ *tv-enabled* 0
        *drc-fb-addr* 0 *drc-fb-w* 854 *drc-fb-h* 480 *drc-fb-stride* 854 *drc-enabled* 0
        *cp-rb-base* 0 *cp-rb-cntl* 0 *cp-rb-rptr* 0 *cp-rb-wptr* 0
        *vbl-count* 0 *gx2-swap-count* 0 *gx2-flip-count* 0 *vpad-hold* 0)
  (dotimes (i 3)
    (setf (aref *ipc-ppc-msg* i) 0 (aref *ipc-ppc-ctrl* i) 0
          (aref *ipc-arm-msg* i) 0 (aref *ipc-arm-ctrl* i) 0
          (aref *lt-intsr* i) 0 (aref *lt-intmr* i) 0))
  nil)

(defun latte-irq-pending-p ()
  "Non-zero when the active core has an enabled Latte IRQ pending."
  (if (/= (logand (aref *lt-intsr* *core-id*) (aref *lt-intmr* *core-id*)) 0) 1 0))

(defun latte-raise-vsync ()
  "Increment VBlank counter and latch VSync IRQ bit (bit 1) for all three cores."
  (setq *vbl-count* (wrap 32 (+ *vbl-count* 1)))
  (dotimes (i 3)
    (setf (aref *lt-intsr* i) (logior (aref *lt-intsr* i) 2)))
  nil)

(defun ipc-service-core (core)
  "Synchronous Starbuck IOSU mailbox stub: acknowledges PPC->ARM send (bit 0) and posts a reply."
  (declare (type u8 core))
  (let ((msg (aref *ipc-ppc-msg* core)))
    (declare (type u32 msg))
    ;; Echo message with high bit cleared and acknowledge (X2=bit 1, Y1=bit 2)
    (setf (aref *ipc-arm-msg* core) (logxor msg #xCAFE0000)
          (aref *ipc-ppc-ctrl* core) (logior (logand (aref *ipc-ppc-ctrl* core) #xFFFFFFFE) #x06)
          (aref *lt-intsr* core) (logior (aref *lt-intsr* core) (ash 1 30))))
  nil)

;; Hollywood/Latte system registers; both address windows are the same registers
(defdevice hollywood :size #x10000 :aligned t)
(defdevreg hollywood timer (#x010) :access :ro :read (wrap 32 (ash (ppu-timebase) -5)))
(defdevreg hollywood intsr (#x030 :count 3 :stride 8) :place (aref *lt-intsr* i) :fields ((causes 0 32 :w1c)))
(defdevreg hollywood intmr (#x034 :count 3 :stride 8) :place (aref *lt-intmr* i))
(defdevreg hollywood version #x214 :access :ro :read #x00000021)
(defdevreg hollywood ipc-ppc-msg  (#x400 :count 3 :stride #x10) :place (aref *ipc-ppc-msg* i))
;; X1 (bit 0) sends to IOSU; a 1 written to an acknowledge bit (1, 2) clears it
(defdevreg hollywood ipc-ppc-ctrl (#x404 :count 3 :stride #x10) :place (aref *ipc-ppc-ctrl* i) :access :ro
  :write ((setf (aref *ipc-ppc-ctrl* i)
                (logior (logandc2 (aref *ipc-ppc-ctrl* i) (logand v #x06))
                        (logand v #x39)))
          (when (/= (logand v 1) 0) (ipc-service-core i))))
(defdevreg hollywood ipc-arm-msg  (#x408 :count 3 :stride #x10) :place (aref *ipc-arm-msg* i))
(defdevreg hollywood ipc-arm-ctrl (#x40C :count 3 :stride #x10) :place (aref *ipc-arm-ctrl* i))
(defdevreg hollywood chip-rev-id #x5A0 :access :ro :read #xCAFE0021)
(define-device-access hollywood :read hollywood-read32 :write hollywood-write32)

;; Latte GPU: the two display controllers, the CP's ring and the blank counter
(defdevice latte :size #x10000 :aligned t)
(defdevreg latte d1grph-enable #x6100 :place *tv-enabled* :access :ro
  :write ((setq *tv-enabled* (if (/= (logand v 1) 0) 1 0))))
(defdevreg latte d1grph-control #x6104 :place *tv-fb-fmt* :access :ro :write ((setq *tv-fb-fmt* (logand v 3))))
(defdevreg latte d1grph-surface #x6110 :place *tv-fb-addr*)
(defdevreg latte d1grph-pitch #x6120 :place *tv-fb-stride* :access :ro
  :write ((when (> v 0) (setq *tv-fb-stride* (min v 1920)))))
(defdevreg latte d1grph-x-end #x6134 :place *tv-fb-w* :access :ro
  :write ((when (> v 0) (setq *tv-fb-w* (min v 1920)))))
(defdevreg latte d1grph-y-end #x6138 :place *tv-fb-h* :access :ro
  :write ((when (> v 0) (setq *tv-fb-h* (min v 1080)))))
(defdevreg latte d2grph-enable #x6900 :place *drc-enabled* :access :ro
  :write ((setq *drc-enabled* (if (/= (logand v 1) 0) 1 0))))
(defdevreg latte d2grph-surface #x6910 :place *drc-fb-addr*)
(defdevreg latte d2grph-pitch #x6920 :place *drc-fb-stride* :access :ro
  :write ((when (> v 0) (setq *drc-fb-stride* (min v 1280)))))
(defdevreg latte d2grph-x-end #x6934 :place *drc-fb-w* :access :ro
  :write ((when (> v 0) (setq *drc-fb-w* (min v 1280)))))
(defdevreg latte d2grph-y-end #x6938 :place *drc-fb-h* :access :ro
  :write ((when (> v 0) (setq *drc-fb-h* (min v 720)))))
(defdevreg latte cp-rb-base #x8000 :place *cp-rb-base*)
(defdevreg latte cp-rb-cntl #x8004 :place *cp-rb-cntl*)
(defdevreg latte cp-rb-rptr #x8010 :place *cp-rb-rptr*)
;; the ring is drained as it is written
(defdevreg latte cp-rb-wptr #x8014 :place *cp-rb-wptr* :access :ro :write ((setq *cp-rb-wptr* v *cp-rb-rptr* v)))
(defdevreg latte vbl-count  #x8040 :place *vbl-count* :access :ro)
(define-device-access latte :read latte-read32 :write latte-write32)
