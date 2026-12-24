;;;; core.lisp - shared USB host controller base struct, bus-master DMA, root-hub & SETUP helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Factored core used by src/dev/usb/{ohci,ehci,xhci}.

(in-package :dev.usb.core)

(defconstant +usb-hc-never+ #xFFFFFFFF)
(defconstant +usb-uframe-ticks+ 500)
(defconstant +usb-hc-visits+ 16384)

;; Standard USB 2.0 PIDs, descriptor types and SETUP request codes ([USB20] 8.3.1, 9.4, 9.5)
(defconstant +usb-pid-out+ 0)
(defconstant +usb-pid-in+ 1)
(defconstant +usb-pid-setup+ 2)

(defconstant +usb-desc-device+ 1)
(defconstant +usb-desc-config+ 2)
(defconstant +usb-desc-string+ 3)
(defconstant +usb-desc-interface+ 4)
(defconstant +usb-desc-endpoint+ 5)

;; SETUP 8-byte packet decoders from little-endian 64-bit word (w0 = lo32, w1 = hi32)
(defun usb-setup-bmrequesttype (setup-lo) (declare (type u32 setup-lo)) (logand setup-lo #xFF))
(defun usb-setup-brequest (setup-lo) (declare (type u32 setup-lo)) (ldb (byte 8 8) setup-lo))
(defun usb-setup-wvalue (setup-lo) (declare (type u32 setup-lo)) (ldb (byte 16 16) setup-lo))
(defun usb-setup-windex (setup-hi) (declare (type u32 setup-hi)) (logand setup-hi #xFFFF))
(defun usb-setup-wlength (setup-hi) (declare (type u32 setup-hi)) (ldb (byte 16 16) setup-hi))

;;; ---- Shared USB host controller base struct -------------------------------------------------

(defstruct (usb-hc (:include dev) (:conc-name usb-hc-))
  (frame-left 0 :type u32)                ; ticks/bit-times to next frame or microframe boundary
  (visits 0 :type u32)                    ; remaining descriptors this frame/microframe may visit
  (fault 0 :type u32)                     ; 0: ok, 1: memory fault noted, 2: signalled
  (mem 0 :type u32)                       ; flat address of bus address 0
  (mask 0 :type u32)                      ; bus address bits selecting a byte of memory
  (wide 0 :type u32)                      ; 0: flat mem window, 1: wide-memory window (host-wmem-*)
  (wide-base 0 :type u64)                 ; bus address mapped to wide-memory physical address 0
  (limit 0 :type u64))                    ; valid byte range of memory

;;; ---- Bus-master DMA memory window (little-endian words and bytes) ---------------------------

(defun usb-hc-set-memory (hc flat mask limit)
  "set HC's flat bus-master memory window: bus address A below LIMIT maps to FLAT + (A & MASK)"
  (declare (type usb-hc hc) (type u32 flat mask) (type u64 limit))
  (setf (usb-hc-wide hc) 0 (usb-hc-wide-base hc) 0
        (usb-hc-mem hc) flat (usb-hc-mask hc) mask (usb-hc-limit hc) limit)
  nil)

(defun usb-hc-set-wide-memory (hc bus-base limit)
  "set HC's wide-memory DMA window: bus address A in [BUS-BASE, BUS-BASE + LIMIT) maps to wide memory A - BUS-BASE"
  (declare (type usb-hc hc) (type u64 bus-base limit))
  (setf (usb-hc-wide hc) 1 (usb-hc-wide-base hc) bus-base (usb-hc-limit hc) limit)
  nil)

;; A machine that keeps something made of its memory (the PS3's lle: recompiled code, hw/usb.lisp) defines this again
(declaim (notinline usb-hc-wide-stored))
(defun usb-hc-wide-stored (pa size)
  "a controller wrote SIZE bytes of wide memory at PA"
  (declare (type u64 pa) (type u32 size) (ignorable pa size))
  nil)

(defun usb-hc-rd8 (hc a)
  "read byte at bus address A, or 0 and note fault when outside memory"
  (declare (type usb-hc hc) (type u64 a))
  (if (= (usb-hc-wide hc) 1)
      (if (and (>= a (usb-hc-wide-base hc)) (< (- a (usb-hc-wide-base hc)) (usb-hc-limit hc)))
          (host-wmem-read8 (- a (usb-hc-wide-base hc)))
          (progn (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)) 0))
      (if (< a (usb-hc-limit hc))
          (mem-read 8 (wrap 32 (+ (usb-hc-mem hc) (logand (wrap 32 a) (usb-hc-mask hc)))) :le)
          (progn (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)) 0))))

(defun usb-hc-wr8 (hc a v)
  "write byte V at bus address A, or note fault when outside memory"
  (declare (type usb-hc hc) (type u64 a) (type u32 v))
  (if (= (usb-hc-wide hc) 1)
      (if (and (>= a (usb-hc-wide-base hc)) (< (- a (usb-hc-wide-base hc)) (usb-hc-limit hc)))
          (progn (usb-hc-wide-stored (- a (usb-hc-wide-base hc)) 1)
                 (host-wmem-write8 (- a (usb-hc-wide-base hc)) (logand v #xFF)))
          (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)))
      (if (< a (usb-hc-limit hc))
          (mem-write 8 (wrap 32 (+ (usb-hc-mem hc) (logand (wrap 32 a) (usb-hc-mask hc)))) (logand v #xFF) :le)
          (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1))))
  nil)

(defun usb-hc-rd32 (hc a)
  "read 32-bit little-endian word at bus address A, or 0 and note fault when outside memory"
  (declare (type usb-hc hc) (type u64 a))
  (if (= (usb-hc-wide hc) 1)
      (if (and (>= a (usb-hc-wide-base hc)) (<= (+ (- a (usb-hc-wide-base hc)) 4) (usb-hc-limit hc)))
          (host-wmem-read32 (- a (usb-hc-wide-base hc)))
          (progn (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)) 0))
      (if (and (< a #xFFFFFFF0) (<= (+ a 4) (usb-hc-limit hc)))
          (mem-read 32 (wrap 32 (+ (usb-hc-mem hc) (logand (wrap 32 a) (usb-hc-mask hc)))) :le)
          (progn (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)) 0))))

(defun usb-hc-wr32 (hc a v)
  "write 32-bit little-endian word V at bus address A, or note fault when outside memory"
  (declare (type usb-hc hc) (type u64 a) (type u32 v))
  (if (= (usb-hc-wide hc) 1)
      (if (and (>= a (usb-hc-wide-base hc)) (<= (+ (- a (usb-hc-wide-base hc)) 4) (usb-hc-limit hc)))
          (progn (usb-hc-wide-stored (- a (usb-hc-wide-base hc)) 4)
                 (host-wmem-write32 (- a (usb-hc-wide-base hc)) v))
          (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1)))
      (if (and (< a #xFFFFFFF0) (<= (+ a 4) (usb-hc-limit hc)))
          (mem-write 32 (wrap 32 (+ (usb-hc-mem hc) (logand (wrap 32 a) (usb-hc-mask hc)))) v :le)
          (when (= (usb-hc-fault hc) 0) (setf (usb-hc-fault hc) 1))))
  nil)

(defun usb-hc-rd64 (hc a)
  "read 64-bit little-endian word at bus address A via two bounds-checked 32-bit reads"
  (declare (type usb-hc hc) (type u64 a))
  (logior (usb-hc-rd32 hc a) (ash (usb-hc-rd32 hc (+ a 4)) 32)))

(defun usb-hc-reg64 (hc off)
  "read 64-bit register whose low word is at byte offset OFF"
  (declare (type usb-hc hc) (type u32 off))
  (logior (dev-reg hc off) (ash (dev-reg hc (+ off 4)) 32)))

;;; ---- Interrupt line, root-hub port decoding, visit budget & periodic stepping ---------------

(defun usb-hc-line (hc)
  "the interrupt line: 1 while it is up"
  (declare (type usb-hc hc))
  (dev-irq hc))

(defun usb-port-index (off base count stride miss)
  "decode root-hub port index at byte offset OFF (stride STRIDE from BASE, COUNT ports), or MISS"
  (declare (type u32 off base count stride miss))
  (if (and (>= off base)
           (< off (+ base (* stride count)))
           (= (logand (- off base) (- stride 1)) 0))
      (floor (- off base) stride)
      miss))

(defmacro usb-hc-visit-p (hc refuse-bit msg)
  "decrement HC's per-frame descriptor visit budget; return T while allowed, else refuse once"
  (let ((h (gensym "HC")))
    `(let ((,h ,hc))
       (cond ((/= (usb-hc-fault ,h) 0) nil)
             ((> (usb-hc-visits ,h) 0) (setf (usb-hc-visits ,h) (- (usb-hc-visits ,h) 1)) t)
             (t (dev-refuse ,h ,refuse-bit ,msg)
                nil)))))

(defun usb-hc-to-event (hc running-p)
  "ticks/bit-times to next boundary while RUNNING-P, else +USB-HC-NEVER+"
  (declare (type usb-hc hc))
  (if running-p (usb-hc-frame-left hc) +usb-hc-never+))

(defmacro usb-hc-advance-loop (hc ticks running-form reload-form boundary-form)
  "advance HC's periodic frame/microframe countdown by TICKS, running BOUNDARY-FORM on each crossing"
  (let ((n (gensym "N")))
    `(let ((,n ,ticks))
       (declare (type u32 ,n))
       (loop while (and ,running-form (/= ,n 0)) do
         (if (< ,n (usb-hc-frame-left ,hc))
             (progn (setf (usb-hc-frame-left ,hc) (- (usb-hc-frame-left ,hc) ,n))
                    (setq ,n 0))
             (progn (setq ,n (- ,n (usb-hc-frame-left ,hc)))
                    (setf (usb-hc-frame-left ,hc) ,reload-form)
                    ,boundary-form)))
       nil)))
