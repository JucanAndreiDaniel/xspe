;;;; jerry.lisp - Jaguar Jerry custom chip ($F10000-$F1FFFF): JPIT1/2, J_INT, JOYSTICK/JOYBUTS,
;;;;              8 KiB DSP local SRAM ($F1B000-$F1CFFF), and clean JRISC DSP execution refusal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.jaguar)

(declaim (type u32 *jpit-cnt* *dsp-flags* *dsp-ctrl* *dsp-pc* *jrisc-refusals*)
         (type (simple-array (unsigned-byte 8) (8192)) *dsp-sram*))

(defparameter *jpit-cnt* 0)
(defparameter *dsp-flags* 0)
(defparameter *dsp-ctrl* 0)
(defparameter *dsp-pc* 0)
(defparameter *jrisc-refusals* 0)
(defparameter *dsp-sram* (make-array 8192 :element-type '(unsigned-byte 8) :initial-element 0))

;;; The registers, 16 bits each. $B000-$CFFF is the DSP's SRAM and no register (the bus map below).
(defdevice jerry :size #x10000 :width 16)
(defdevreg jerry jpit1         #x0000 :var *jpit1* :access :wo)
(defdevreg jerry jpit2         #x0002 :var *jpit2* :access :wo :write ((setq *jpit-cnt* v)))
;; J_INT: a read gives the pending bits; a write stores the enables, and bits 8-13 clear pending ones
(defdevreg jerry int-pending   #x0020 :var *j-int-pend* :access :ro)
(defdevreg jerry int-control   #x0020 :var *j-int-enable* :access :wo :keep #x003F
  :write ((setq *j-int-pend* (logand *j-int-pend* (logxor #xFFFF (ldb (byte 6 8) v))))))
;; active low, all released. A write selects the joypad matrix's row (bit 15 = audio mute) and leaves the high byte 1
(defdevreg jerry joystick      #x4000 :var *joystick* :reset #xFFFF
  :write ((setq *joystick* (logior #xFF00 (logand v #x00FF)))))
;; active-low fire buttons (released) and bit 4 NTSC = 1
(defdevreg jerry joybuts       #x4002 :var *joybuts* :access :ro :reset #x001F)
(defdevreg jerry dsp-flags-high #xA100 :place (ldb (byte 16 16) *dsp-flags*))
(defdevreg jerry dsp-flags-low  #xA102 :place (ldb (byte 16 0) *dsp-flags*))
(defdevreg jerry dsp-pc-high    #xA110 :place (ldb (byte 16 16) *dsp-pc*))
(defdevreg jerry dsp-pc-low     #xA112 :place (ldb (byte 16 0) *dsp-pc*))
(defdevreg jerry dsp-ctrl-high  #xA114 :place (ldb (byte 16 16) *dsp-ctrl*))
;; D_CTRL: bit 0 is GO, which nothing runs yet
(defdevreg jerry dsp-ctrl-low   #xA116 :place (ldb (byte 16 0) *dsp-ctrl*) :keep #xFFFE
  :write ((when (/= (logand v 1) 0)
            (setq *jrisc-refusals* (+ *jrisc-refusals* 1)
                  *jag-stop* 2)
            (say 0 "jaguar: Jerry JRISC DSP execution (D_CTRL GO=1, D_PC 0x"
                 (hex *dsp-pc* 6) ") is not described yet"))))
(define-device-access jerry :read jerry-reg-read :write jerry-reg-write)

(defun jerry-reset ()
  (jerry-registers-reset)
  (setq *jpit-cnt* 0 *dsp-flags* 0 *dsp-ctrl* 0 *dsp-pc* 0)
  (dotimes (i 8192) (setf (aref *dsp-sram* i) 0))
  nil)

(defun jerry-step-line ()
  "Tick Jerry programmable timer (JPIT1/JPIT2) once per scanline."
  (when (and (> *jpit1* 0) (> *jpit2* 0))
    (if (> *jpit-cnt* 0)
        (setq *jpit-cnt* (- *jpit-cnt* 1))
        (progn
          (setq *jpit-cnt* *jpit2*
                *j-int-pend* (logior *j-int-pend* #x0008)) ; bit 3: Timer 1
          (when (/= (logand *j-int-pend* *j-int-enable*) 0)
            (tom-raise-irq #x0010)))))  ; bit 4 in Tom INT1: Jerry IRQ
  nil)

(defun jerry-sram-w8 (off v)
  (declare (type u32 off) (type u8 v))
  (setf (aref *dsp-sram* (logand off #x1FFF)) v)
  nil)

(defun jerry-sram-r16 (off)
  (declare (type u32 off))
  (logior (ash (aref *dsp-sram* off) 8) (aref *dsp-sram* (+ off 1))))

(defun jerry-sram-w16 (off v)
  (declare (type u32 off) (type u16 v))
  (setf (aref *dsp-sram* off) (ldb (byte 8 8) v)
        (aref *dsp-sram* (+ off 1)) (ldb (byte 8 0) v))
  nil)

;; The DSP's SRAM lies in the middle of the registers: its line stands first. JERRY-READ16 and JERRY-WRITE16 take
;; the offset from $F10000. The bytes are the board's (bus.lisp): a map needs the size, its lines answer 16 bits alone.
(defbusmap jerry (:bits 16 :sizes (8 16) :order :be :aligned :even :open 0)
  (dsp-sram  #xB000 #x2000  :read (jerry-sram-r16 off) :write (jerry-sram-w16 off v) :sizes (16))
  (registers #x0000 #x10000 :read (jerry-reg-read off) :write (jerry-reg-write off v) :sizes (16)))

(defun jerry-read32 (off)
  (declare (type u32 off))
  (logior (ash (jerry-read16 off) 16) (jerry-read16 (+ off 2))))

(defun jerry-write32 (off v)
  (declare (type u32 off v))
  (jerry-write16 off (ldb (byte 16 16) v))
  (jerry-write16 (+ off 2) (ldb (byte 16 0) v))
  nil)
