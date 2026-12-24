;;;; mem.lisp - TRS-80 Color Computer memory map: dual MC6821 PIAs, MC6883 SAM, and 6809 bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.coco)

(defun coco-update-irqs ()
  (setf (m6809-irq *cpu*) (pia-irq-p *pia0*)
        (m6809-firq *cpu*) (pia-irq-p *pia1*))
  nil)

;;; The MC6883's control bits, FFC0h-FFDFh: each has two addresses, a write to the even one clears it, to the odd one sets
;;; it (I0), whatever the byte. V0-V2 the video mode, F0-F6 the picture's address in 512 bytes, TY the map that is all RAM.
(defmacro sam-bit (place bit) `(setq ,place (if (= i0 0) (logand ,place (lognot (ash 1 ,bit))) (logior ,place (ash 1 ,bit)))))
(defdevice sam :size 32 :width 8)
(defdevreg sam video-mode (0 :count (2 3) :stride (1 2)) :access :wo :keep 0 :write ((sam-bit *sam-vmode* i1)))
(defdevreg sam picture (6 :count (2 7) :stride (1 2)) :access :wo :keep 0 :write ((sam-bit *sam-vbase* (+ i1 9))))
(defdevreg sam all-ram (30 :count 2) :access :wo :keep 0 :write ((setq *sam-allram* i)))
(define-device-access sam :write sam-strobe)

;;; ---- 6809 bus (src/isa/m6809) ------------------------------------------------------------------

(defun coco-pia1-write (reg v)
  "PIA1's register REG takes V: its port B is the VDG's mode, its port A and CB2 the DAC"
  (declare (type u8 reg v))
  (pia-write *pia1* reg v)
  (setq *vdg-ctrl* (logand (pia-out-b *pia1*) #xF8))
  (coco-dac-update)
  nil)

;; A peek of a PIA's window reads the RAM under it. The vectors (FFF2h-FFFFh) read the RAM, ROM or not.
(defbusmap coco-bus (:bits 16 :sizes (8) :open #xFF :peek ((8 coco-peek8)) :for ((isa.m6809::m6809-bus)))
  (pia0  #xFF00 #x20 :mirror 4 :read (pia-read *pia0* off) :write (pia-write *pia0* off v) :after (coco-update-irqs)
         :peek (mem-read 8 (+ +ram+ a)))
  (pia1  #xFF20 #x20 :mirror 4 :read (pia-read *pia1* off) :write (coco-pia1-write off v) :after (coco-update-irqs)
         :peek (mem-read 8 (+ +ram+ a)))
  (sam   #xFFC0 #x20 :write (sam-strobe off v))
  ;; what reaches the RAM marks the picture's page first
  (marks #x0000 #x10000 :write (mark-picture-page *ram-marks* 512 a) :also t)
  (rom   #xC000 #x3F00 :rom +rom+ :wraps *rom-size* :when (and (= *sam-allram* 0) (> *rom-size* 0)))
  (ram   #x0000 #x10000 :ram +ram+))
