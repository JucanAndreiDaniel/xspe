;;;; cia.lisp - Amiga 500 dual MOS 8520 CIA-A (BFE001h) and CIA-B (BFD000h).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

;; Forward-declared Paula interrupt hook (defined in custom.lisp)
(declaim (notinline paula-raise-irq))

;; CIA 0 = CIA-A (raises Paula PORTS bit 3, Level 2; PRA bit 0 = OVL)
;; CIA 1 = CIA-B (raises Paula EXTER bit 13, Level 6)
(declaim (type u8 *ciaa-ovl*)
         (type (simple-array (unsigned-byte 8) (2))
               *cia-pra* *cia-prb* *cia-ddra* *cia-ddrb*
               *cia-icr-data* *cia-icr-mask* *cia-cra* *cia-crb* *cia-sdr*)
         (type (simple-array (unsigned-byte 16) (2))
               *cia-ta* *cia-ta-latch* *cia-tb* *cia-tb-latch*)
         (type (simple-array (unsigned-byte 32) (2)) *cia-tod*))

(defparameter *ciaa-ovl* 0)
(defparameter *cia-pra*      (make-array 2 :element-type '(unsigned-byte 8) :initial-element #xFF))
(defparameter *cia-prb*      (make-array 2 :element-type '(unsigned-byte 8) :initial-element #xFF))
(defparameter *cia-ddra*     (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-ddrb*     (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-icr-data* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-icr-mask* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-cra*      (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-crb*      (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-sdr*      (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *cia-ta*       (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))
(defparameter *cia-ta-latch* (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))
(defparameter *cia-tb*       (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))
(defparameter *cia-tb-latch* (make-array 2 :element-type '(unsigned-byte 16) :initial-element #xFFFF))
(defparameter *cia-tod*      (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0))

(defun cia-reset (with-ovl)
  (declare (type u8 with-ovl))
  (setq *ciaa-ovl* with-ovl)
  (dotimes (i 2)
    (setf (aref *cia-pra* i) (if (and (= i 0) (= with-ovl 1)) #xFF #xFE)
          (aref *cia-prb* i) #xFF (aref *cia-ddra* i) 0 (aref *cia-ddrb* i) 0
          (aref *cia-icr-data* i) 0 (aref *cia-icr-mask* i) 0
          (aref *cia-cra* i) 0 (aref *cia-crb* i) 0 (aref *cia-sdr* i) 0
          (aref *cia-ta* i) #xFFFF (aref *cia-ta-latch* i) #xFFFF
          (aref *cia-tb* i) #xFFFF (aref *cia-tb-latch* i) #xFFFF
          (aref *cia-tod* i) 0))
  nil)

(defun cia-trigger-irq (id bit)
  (declare (type u8 id bit))
  (setf (aref *cia-icr-data* id) (logior (aref *cia-icr-data* id) bit))
  (when (/= (logand (aref *cia-icr-data* id) (aref *cia-icr-mask* id)) 0)
    (setf (aref *cia-icr-data* id) (logior (aref *cia-icr-data* id) #x80))
    (paula-raise-irq (if (= id 0) #x0008 #x2000))) ; PORTS (bit 3) or EXTER (bit 13)
  nil)

(defun cia-step-line ()
  "Advance CIA-A and CIA-B timers by one scanline (~45 E-clock ticks) and CIA-B HSync TOD."
  ;; CIA-B TOD ticks on HSync
  (setf (aref *cia-tod* 1) (logand (+ (aref *cia-tod* 1) 1) #xFFFFFF))
  (dotimes (i 2)
    (when (/= (logand (aref *cia-cra* i) 1) 0)
      (let ((cur (aref *cia-ta* i)))
        (declare (type u16 cur))
        (if (<= cur 45)
            (progn
              (setf (aref *cia-ta* i) (aref *cia-ta-latch* i))
              (when (/= (logand (aref *cia-cra* i) 8) 0)
                (setf (aref *cia-cra* i) (logand (aref *cia-cra* i) #xFE)))
              (cia-trigger-irq i 1))
            (setf (aref *cia-ta* i) (- cur 45)))))
    (when (/= (logand (aref *cia-crb* i) 1) 0)
      (let ((cur (aref *cia-tb* i)))
        (declare (type u16 cur))
        (if (<= cur 45)
            (progn
              (setf (aref *cia-tb* i) (aref *cia-tb-latch* i))
              (when (/= (logand (aref *cia-crb* i) 8) 0)
                (setf (aref *cia-crb* i) (logand (aref *cia-crb* i) #xFE)))
              (cia-trigger-irq i 2))
            (setf (aref *cia-tb* i) (- cur 45))))))
  nil)

(defun cia-vblank ()
  "Tick CIA-A 50 Hz TOD counter on VBlank."
  (setf (aref *cia-tod* 0) (logand (+ (aref *cia-tod* 0) 1) #xFFFFFF))
  nil)

;;; ---- the registers ------------------------------------------------------------------------------
;; One window for both chips: CIA-A's 16 registers, then CIA-B's (I is the chip). Unlike the 6526, a write to the
;; TOD (8..10) is dropped here, and there is no fourth TOD byte.

(defun cia-icr-take (id)
  "the ICR's flags, which the read clears"
  (declare (type u8 id))
  (let ((v (aref *cia-icr-data* id)))
    (declare (type u8 v))
    (setf (aref *cia-icr-data* id) 0)
    v))

(defun cia-icr-put (id v)
  "bit 7 of V says whether its other bits are set in the mask or cleared from it"
  (declare (type u8 id v))
  (if (logbitp 7 v)
      (setf (aref *cia-icr-mask* id) (logior (aref *cia-icr-mask* id) (logand v #x1F)))
      (setf (aref *cia-icr-mask* id) (logandc2 (aref *cia-icr-mask* id) (logand v #x1F))))
  nil)

(defdevice cia8520 :size #x20 :width 8)
(defdevreg cia8520 pra  (0  :count 2 :stride 16) :place (aref *cia-pra* i)
  :write ((when (= i 0) (setq *ciaa-ovl* (logand v 1)))))
(defdevreg cia8520 prb  (1  :count 2 :stride 16) :place (aref *cia-prb* i))
(defdevreg cia8520 ddra (2  :count 2 :stride 16) :place (aref *cia-ddra* i))
(defdevreg cia8520 ddrb (3  :count 2 :stride 16) :place (aref *cia-ddrb* i))
(defdevreg cia8520 ta-low        (4 :count 2 :stride 16) :access :ro :read (ldb (byte 8 0) (aref *cia-ta* i)))
(defdevreg cia8520 ta-latch-low  (4 :count 2 :stride 16) :access :wo :place (ldb (byte 8 0) (aref *cia-ta-latch* i)))
(defdevreg cia8520 ta-high       (5 :count 2 :stride 16) :access :ro :read (ldb (byte 8 8) (aref *cia-ta* i)))
(defdevreg cia8520 ta-latch-high (5 :count 2 :stride 16) :access :wo :place (ldb (byte 8 8) (aref *cia-ta-latch* i))
  :write ((when (= (logand (aref *cia-cra* i) 1) 0) (setf (aref *cia-ta* i) (aref *cia-ta-latch* i)))))
(defdevreg cia8520 tb-low        (6 :count 2 :stride 16) :access :ro :read (ldb (byte 8 0) (aref *cia-tb* i)))
(defdevreg cia8520 tb-latch-low  (6 :count 2 :stride 16) :access :wo :place (ldb (byte 8 0) (aref *cia-tb-latch* i)))
(defdevreg cia8520 tb-high       (7 :count 2 :stride 16) :access :ro :read (ldb (byte 8 8) (aref *cia-tb* i)))
(defdevreg cia8520 tb-latch-high (7 :count 2 :stride 16) :access :wo :place (ldb (byte 8 8) (aref *cia-tb-latch* i))
  :write ((when (= (logand (aref *cia-crb* i) 1) 0) (setf (aref *cia-tb* i) (aref *cia-tb-latch* i)))))
(defdevreg cia8520 tod-low  (8  :count 2 :stride 16) :access :ro :place (ldb (byte 8 0) (aref *cia-tod* i)))
(defdevreg cia8520 tod-mid  (9  :count 2 :stride 16) :access :ro :place (ldb (byte 8 8) (aref *cia-tod* i)))
(defdevreg cia8520 tod-high (10 :count 2 :stride 16) :access :ro :place (ldb (byte 8 16) (aref *cia-tod* i)))
(defdevreg cia8520 sdr (12 :count 2 :stride 16) :place (aref *cia-sdr* i))
(defdevreg cia8520 icr (13 :count 2 :stride 16) :keep 0 :read (cia-icr-take i) :read-acts t
  :write ((cia-icr-put i v)))
;; bit 4 loads the timer from its latch and is not kept
(defdevreg cia8520 cra (14 :count 2 :stride 16) :keep #xEF :place (aref *cia-cra* i)
  :write ((when (logbitp 4 v) (setf (aref *cia-ta* i) (aref *cia-ta-latch* i)))))
(defdevreg cia8520 crb (15 :count 2 :stride 16) :keep #xEF :place (aref *cia-crb* i)
  :write ((when (logbitp 4 v) (setf (aref *cia-tb* i) (aref *cia-tb-latch* i)))))
(define-device-access cia8520)

(defun cia-read8 (id reg)
  (declare (type u8 id reg))
  (cia8520-read (logior (ash id 4) (logand reg #xF))))

(defun cia-write8 (id reg v)
  (declare (type u8 id reg v))
  (cia8520-write (logior (ash id 4) (logand reg #xF)) v)
  nil)
