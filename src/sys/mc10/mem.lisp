;;;; mem.lisp - TRS-80 MC-10 memory map, MC6803 internal ports/RAM/timer & bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; MC6803 64 KiB address space:
;;;;   0000h-001Fh  MC6803 internal I/O (Port 1/2 DDR & Data, TCSR 08h, FRC 09h-0Ah, OCR 0Bh-0Ch)
;;;;   0080h-00FFh  128-byte MC6803 internal scratchpad RAM
;;;;   4000h-8FFFh  20 KiB external RAM (4 KiB internal + 16 KiB RAM pack; VRAM at 4000h)
;;;;   9000h-BFFFh  Keyboard matrix read / VDG & 1-bit sound latch write (BFFFh)
;;;;   C000h-FFFFh  8 KiB System ROM (E000h-FFFFh, mirrored at C000h-DFFFh)

(in-package :sys.mc10)

(declaim (type u8 *p1-ddr* *p2-ddr* *p1-data* *p2-data* *tcsr* *tcsr-read* *kbd-cols*)
         (type u16 *timer-cnt* *timer-ocr* *timer-icr*))

(defparameter *p1-ddr* 0)
(defparameter *p2-ddr* 0)
(defparameter *p1-data* #xFF)
(defparameter *p2-data* #xFF)
(defparameter *tcsr* 0)
(defparameter *tcsr-read* 0)
(defparameter *kbd-cols* #xFF)
(defparameter *timer-cnt* 0)
(defparameter *timer-ocr* #xFFFF)
(defparameter *timer-icr* 0)

(defun mc10-mem-power-on ()
  (setq *p1-ddr* 0 *p2-ddr* 0 *p1-data* #xFF *p2-data* #xFF
        *tcsr* 0 *tcsr-read* 0 *kbd-cols* #xFF
        *timer-cnt* 0 *timer-ocr* #xFFFF *timer-icr* 0
        *vdg-latch* 0 *sound-bit* 0)
  nil)

(defun mc10-update-irqs ()
  (setf (m6800-ocf *cpu*) (if (and (logbitp 6 *tcsr*) (logbitp 3 *tcsr*)) 1 0)
        (m6800-tof *cpu*) (if (and (logbitp 5 *tcsr*) (logbitp 2 *tcsr*)) 1 0)
        (m6800-icf *cpu*) (if (and (logbitp 7 *tcsr*) (logbitp 4 *tcsr*)) 1 0))
  nil)

(defun mc10-timer-advance (dt)
  "advance MC6803 16-bit free-running counter by DT cycles and check OCR/TOF"
  (declare (type u32 dt))
  (let* ((old *timer-cnt*)
         (sum (+ (the u32 old) dt))
         (new (logand sum #xFFFF)))
    (declare (type u16 old new) (type u32 sum))
    ;; Check Output Compare match (OCR crossed in (old, old+dt])
    (let ((ocr *timer-ocr*))
      (declare (type u16 ocr))
      (when (or (and (< old ocr) (>= sum ocr))
                (and (>= sum #x10000) (<= ocr new)))
        (setq *tcsr* (logior *tcsr* #x40)))) ; OCF
    (when (>= sum #x10000)
      (setq *tcsr* (logior *tcsr* #x20)))   ; TOF
    (setq *timer-cnt* new)
    (mc10-update-irqs))
  nil)

;;; ---- the bus: the MC6803's internal ports, its RAM, the board --------------------------------------
;; a read of TCSR arms the flag clears; with it armed, a read of the counter's high byte drops TOF and a
;; write of either byte of the compare register drops OCF. Bits 7..5 of TCSR are read-only status
(defbusmap mc10 (:bits 16 :sizes (8) :open #xFF :for ((isa.m6800::m6800-bus)))
  (p1-ddr  #x0000 1 :value *p1-ddr*)
  (p2-ddr  #x0001 1 :value *p2-ddr*)
  (p1-data #x0002 1 :value *p1-data*)
  (p2-data #x0003 1 :value *p2-data*)
  (tcsr    #x0008 1 :value *tcsr* :access :ro :after-read (setq *tcsr-read* 1))
  (tcsr-w  #x0008 1 :write (setq *tcsr* (logior (logand *tcsr* #xE0) (logand v #x1F))) :after-write (mc10-update-irqs))
  (frc-ack #x0009 1 :when (= *tcsr-read* 1) :read (ash *timer-cnt* -8)
           :after-read (setq *tcsr* (logand *tcsr* #xDF) *tcsr-read* 0) :after (mc10-update-irqs))
  ;; a write of the counter resets it to FFF8h
  (frc-h   #x0009 1 :read (ash *timer-cnt* -8) :write (setq *timer-cnt* #xFFF8))
  (frc-l   #x000A 1 :read (logand *timer-cnt* #xFF))
  (ocr-h-ack #x000B 1 :when (= *tcsr-read* 1)
             :write (setq *timer-ocr* (logior (ash v 8) (logand *timer-ocr* #xFF)))
             :after-write (setq *tcsr* (logand *tcsr* #xBF) *tcsr-read* 0) :after (mc10-update-irqs))
  (ocr-h   #x000B 1 :read (ash *timer-ocr* -8)
           :write (setq *timer-ocr* (logior (ash v 8) (logand *timer-ocr* #xFF))))
  (ocr-l-ack #x000C 1 :when (= *tcsr-read* 1)
             :write (setq *timer-ocr* (logior (logand *timer-ocr* #xFF00) v))
             :after-write (setq *tcsr* (logand *tcsr* #xBF) *tcsr-read* 0) :after (mc10-update-irqs))
  (ocr-l   #x000C 1 :read (logand *timer-ocr* #xFF) :write (setq *timer-ocr* (logior (logand *timer-ocr* #xFF00) v)))
  (icr-h   #x000D 1 :read (ash *timer-icr* -8))
  (icr-l   #x000E 1 :read (logand *timer-icr* #xFF))
  (iram    #x0080 #x80 :ram +iram+)
  (marks   #x4000 #x5000 :write (mark-picture-page *ram-marks* 512 off) :also t)
  (ram     #x4000 #x5000 :ram +ram+)
  ;; the keyboard is read and the VDG's and sound's latch written at the same addresses
  (kbd     #x9000 #x3000 :value *kbd-cols* :access :ro)
  (latch   #x9000 #x3000 :write (setq *vdg-latch* v *sound-bit* (ldb (byte 1 7) v)))
  (rom     #xC000 #x4000 :rom +rom+ :mirror #x2000))
