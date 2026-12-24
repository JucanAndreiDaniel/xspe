;;;; bus.lisp - Saturn dual SH-2 memory map and SH7604 on-chip peripherals (DIVU, FRT, INTC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.saturn)

(declaim (type u64 *sat-unmapped*)
         (type (simple-array (unsigned-byte 32) (2)) *div-dvsr* *div-dvcr* *div-dvdnth* *div-dvdntl*)
         (type (simple-array (unsigned-byte 8) (2)) *frt-tier* *frt-ftcsr* *frt-tcr* *frt-tocr*)
         (type (simple-array (unsigned-byte 16) (2)) *frt-icr* *frt-ocra* *frt-ocrb*))

(defparameter *sat-unmapped* 0)
(defparameter *div-dvsr*   (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *div-dvcr*   (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *div-dvdnth* (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *div-dvdntl* (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *frt-tier*   (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *frt-ftcsr*  (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *frt-tcr*    (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *frt-tocr*   (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *frt-icr*    (make-array 2 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *frt-ocra*   (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))
(defparameter *frt-ocrb*   (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))

(defun bus-reset ()
  (setq *sat-unmapped* 0)
  (dotimes (i 2)
    (setf (aref *div-dvsr* i) 0 (aref *div-dvcr* i) 0
          (aref *div-dvdnth* i) 0 (aref *div-dvdntl* i) 0
          (aref *frt-tier* i) 0 (aref *frt-ftcsr* i) 0
          (aref *frt-tcr* i) 0 (aref *frt-tocr* i) 0
          (aref *frt-icr* i) 0 (aref *frt-ocra* i) #xFFFF (aref *frt-ocrb* i) #xFFFF))
  nil)

(defun sh7604-div32 (c dvdnt)
  "32-bit signed division DVDNT / DVSR for SH-2 core C."
  (declare (type u8 c) (type u32 dvdnt))
  (let ((dvsr (sext 32 (aref *div-dvsr* c)))
        (num (sext 32 dvdnt)))
    (declare (type (signed-byte 64) dvsr num))
    (if (= dvsr 0)
        (setf (aref *div-dvcr* c) (logior (aref *div-dvcr* c) 1)
              (aref *div-dvdntl* c) (if (< num 0) #x80000000 #x7FFFFFFF)
              (aref *div-dvdnth* c) dvdnt)
        (let ((q (truncate num dvsr))
              (r (rem num dvsr)))
          (declare (type (signed-byte 64) q r))
          (setf (aref *div-dvdntl* c) (wrap 32 q)
                (aref *div-dvdnth* c) (wrap 32 r)))))
  nil)

(defun sh7604-div64 (c dvdntl)
  "64-bit signed division (DVDNTH:DVDNTL) / DVSR for SH-2 core C."
  (declare (type u8 c) (type u32 dvdntl))
  (let ((dvsr (sext 32 (aref *div-dvsr* c)))
        (num (+ (ash (sext 32 (aref *div-dvdnth* c)) 32) dvdntl)))
    (declare (type (signed-byte 64) dvsr num))
    (if (= dvsr 0)
        (setf (aref *div-dvcr* c) (logior (aref *div-dvcr* c) 1)
              (aref *div-dvdntl* c) #x7FFFFFFF)
        (let ((q (truncate num dvsr))
              (r (rem num dvsr)))
          (declare (type (signed-byte 64) q r))
          (setf (aref *div-dvdntl* c) (wrap 32 q)
                (aref *div-dvdnth* c) (wrap 32 r)))))
  nil)

;;; ---- the SH7604's own registers, of the SH-2 that runs -----------------------------------------

;; the free-running timer, bytes: FRC counts with the clock, ICR is what the other SH-2's doorbell latched
(defdevice frt :size #x10 :width 8)
(defdevreg frt tier  #x0 :place (aref *frt-tier* *active-sh2*))
(defdevreg frt ftcsr #x1 :place (aref *frt-ftcsr* *active-sh2*) :fields ((flags 0 8 :w0c)))
(defdevreg frt frc-h #x2 :access :ro :moves t :read (ldb (byte 8 11) *now*))
(defdevreg frt frc-l #x3 :access :ro :moves t :read (ldb (byte 8 3) *now*))
(defdevreg frt tcr   #x6 :place (aref *frt-tcr* *active-sh2*))
(defdevreg frt tocr  #x7 :place (aref *frt-tocr* *active-sh2*))
(defdevreg frt icr-h #x8 :access :ro :read (ldb (byte 8 8) (aref *frt-icr* *active-sh2*)))
(defdevreg frt icr-l #x9 :access :ro :read (ldb (byte 8 0) (aref *frt-icr* *active-sh2*)))
(define-device-access frt)

;; the division unit, words: a write of the dividend divides, by 32 bits at 04h and by 64 at 14h
(defdevice divu :size #x20)
(defdevreg divu dvsr       #x00 :place (aref *div-dvsr* *active-sh2*))
(defdevreg divu dvdnt      #x04 :keep 0 :read (aref *div-dvdntl* *active-sh2*) :write ((sh7604-div32 *active-sh2* v)))
(defdevreg divu dvcr       #x08 :place (aref *div-dvcr* *active-sh2*))
(defdevreg divu dvdnth     #x10 :place (aref *div-dvdnth* *active-sh2*))
(defdevreg divu dvdntl     #x14 :keep 0 :read (aref *div-dvdntl* *active-sh2*) :write ((sh7604-div64 *active-sh2* v)))
(defdevreg divu dvdnth-too #x18 :place (aref *div-dvdnth* *active-sh2*))
(defdevreg divu dvdntl-too #x1C :place (aref *div-dvdntl* *active-sh2*))
(define-device-access divu)

(defun sat-unmapped ()
  (setq *sat-unmapped* (+ *sat-unmapped* 1))
  0)

(defun sat-doorbell (c v)
  "a write latches SH-2 C's FRT input capture flag (FTCSR bit 7)"
  (declare (type u8 c) (type u32 v))
  (setf (aref *frt-ftcsr* c) (logior (aref *frt-ftcsr* c) #x80)
        (aref *frt-icr* c) (ldb (byte 16 0) v))
  nil)

;;; ---- the map --------------------------------------------------------------------------------
;; Below 40000000h the chips repeat every 128 MiB (the :decode lines). Each SH-2 has its own cache RAM.

(defbusmap sat (:bits 32 :sizes (8 16 32) :order :be :aligned t
                :default (:read (sat-unmapped) :write (sat-unmapped)))
  (wramh  (:decode #xC7F00000 #x06000000) :ram +wramh-base+ :mirror #x100000)
  (wraml  (:decode #xC7F00000 #x00200000) :ram +wraml-base+ :mirror #x100000)
  (bios   (:decode #xC7F80000 #x00000000) :ram +bios-base+ :mirror #x80000)
  (cache0 #xC0000000 #x1000 :ram +cache-ram0+ :when (= *active-sh2* 0))
  (cache1 #xC0000000 #x1000 :ram +cache-ram1+)
  (vdp1-vram (:decode #xC7F80000 #x05C00000) :ram +vdp1-vram+ :mirror #x80000)
  (vdp2-vram (:decode #xC7F80000 #x05E00000) :ram +vdp2-vram+ :mirror #x80000)
  (vdp1-fb   (:decode #xC7FC0000 #x05C80000) :ram +vdp1-fb+ :mirror #x40000)
  (vdp2-cram (:decode #xC7FFF000 #x05F00000) :ram +vdp2-cram+ :mirror #x1000)
  (scsp-ram  (:decode #xC7F80000 #x05A00000) :ram +scsp-ram+ :mirror #x80000)
  (backup    (:decode #xC7FF0000 #x00180000) :ram +bup-ram+ :mirror #x10000)
  (divu   #xFFFFFF00 #x20 :sizes (32) :read (divu-read off) :write (divu-write off v))
  (frt    #xFFFFFE10 #x10 :sizes (8 16) :width 8 :read (frt-read off) :write (frt-write off v))
  (onchip #xFFFFFE00 #x200 :read 0 :write :ignored)
  ;; a size that a chip does not take goes on to the default: it counts as unmapped and reads 0
  (scu    (:decode #xC7FFFF00 #x05FE0000) :read (scu-read32 off) :width 32 :part :read :mirror #x100)
  (scu-w  (:decode #xC7FFFF00 #x05FE0000) :write (scu-write32 off v) :sizes (32) :mirror #x100)
  (vdp2   (:decode #xC7FFFE00 #x05F80000) :read (vdp2-read16 off) :width 16 :part :read :mirror #x200)
  (vdp2-w (:decode #xC7FFFE00 #x05F80000) :write (vdp2-write16 off v) :width 16 :sizes (16 32) :mirror #x200)
  (vdp1   (:decode #xC7FFFFE0 #x05D00000) :read (vdp1-read16 off) :width 16 :part :read :mirror #x20)
  (vdp1-w (:decode #xC7FFFFE0 #x05D00000) :write (vdp1-write16 off v) :width 16 :sizes (16 32) :mirror #x20)
  (smpc   (:decode #xC7FFFF80 #x00100000) :sizes (8) :read (smpc-read8 off) :write (smpc-write8 off v) :mirror #x80)
  (minit  (:decode #xC7800000 #x01000000) :sizes (16 32) :write (sat-doorbell 1 v))
  (sinit  (:decode #xC7800000 #x01800000) :sizes (16 32) :write (sat-doorbell 0 v))
  (sound  (:decode #xC7FFF000 #x05B00000) :read 0 :write :ignored)
  (cd     (:decode #xC7F80000 #x05800000) :read 0 :write :ignored)
  (cd-end (:decode #xC7FF0000 #x05880000) :read 0 :write :ignored))

(defun sat-peek32 (pa)
  "the monitor's read; it is SAT-READ32, with what that does to a device and to *SAT-UNMAPPED*"
  (declare (type u32 pa))
  (sat-read32 pa))

;;; ---- XSPE_SH_BUS hooks (redefine ISA.SH:SH-BUS-*) ------------------------------------------

(defun sh-bus-read8 (a)   (declare (type u32 a)) (sat-read8 a))
(defun sh-bus-read16 (a)  (declare (type u32 a)) (sat-read16 a))
(defun sh-bus-read32 (a)  (declare (type u32 a)) (sat-read32 a))
(defun sh-bus-write8 (a v)  (declare (type u32 a) (type u8 v))  (sat-write8 a v))
(defun sh-bus-write16 (a v) (declare (type u32 a) (type u16 v)) (sat-write16 a v))
(defun sh-bus-write32 (a v) (declare (type u32 a v))            (sat-write32 a v))
