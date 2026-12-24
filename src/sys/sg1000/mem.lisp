;;;; mem.lisp - SG-1000 memory map, i8255 joystick ports, and Z80 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Z80 memory map:
;;;;   0000h-BFFFh  Cartridge ROM (up to 48 KiB; smaller ROMs mirror)
;;;;   C000h-FFFFh  1 KiB Work RAM (C000h-C3FFh mirrored across 16 KiB)
;;;;
;;;; Z80 I/O map:
;;;;   40h-7Fh      SN76489 PSG (write)
;;;;   80h-BFh      TMS9918A VDP (even = VRAM data BEh, odd = status/ctrl BFh)
;;;;   C0h-FFh      Intel 8255A PPI (DCh = Port A, DDh = Port B, DEh = Port C, DFh = Ctrl)

(in-package :sys.sg1000)

(declaim (type u8 *sg-port-a* *sg-port-b*))
(defparameter *sg-port-a* #xFF)
(defparameter *sg-port-b* #xFF)

(defun sg1000-io-power-on ()
  (setq *sg-port-a* #xFF *sg-port-b* #xFF)
  (ppi-set-in 0 #xFF)
  (ppi-set-in 1 #xFF)
  (ppi-set-in 2 #xFF)
  nil)

(defun sg1000-pad-set (player mask)
  "map generic host pad MASK (0=A, 1=B, 4=Up, 5=Down, 6=Left, 7=Right) to active-low SG-1000 PPI ports"
  (declare (type u8 player) (type u16 mask))
  (if (= (logand player 1) 0)
      (let ((a (logior (logand *sg-port-a* #xC0) #x3F)))
        (declare (type u8 a))
        (when (logbitp 4 mask) (setq a (logand a #xFE))) ; P1 Up
        (when (logbitp 5 mask) (setq a (logand a #xFD))) ; P1 Down
        (when (logbitp 6 mask) (setq a (logand a #xFB))) ; P1 Left
        (when (logbitp 7 mask) (setq a (logand a #xF7))) ; P1 Right
        (when (logbitp 0 mask) (setq a (logand a #xEF))) ; P1 B1
        (when (logbitp 1 mask) (setq a (logand a #xDF))) ; P1 B2
        (setq *sg-port-a* a))
      (let ((a (logior (logand *sg-port-a* #x3F) #xC0))
            (b #xFF))
        (declare (type u8 a b))
        (when (logbitp 4 mask) (setq a (logand a #xBF))) ; P2 Up
        (when (logbitp 5 mask) (setq a (logand a #x7F))) ; P2 Down
        (when (logbitp 6 mask) (setq b (logand b #xFE))) ; P2 Left
        (when (logbitp 7 mask) (setq b (logand b #xFD))) ; P2 Right
        (when (logbitp 0 mask) (setq b (logand b #xFB))) ; P2 B1
        (when (logbitp 1 mask) (setq b (logand b #xF7))) ; P2 B2
        (setq *sg-port-a* a *sg-port-b* b)))
  (ppi-set-in 0 *sg-port-a*)
  (ppi-set-in 1 *sg-port-b*)
  nil)

;;; ---- Z80 bus (src/isa/z80/bus.lisp): 64 KiB of memory, and the ports ------------------------------

(defbusmap sg1000 (:bits 16 :sizes (8) :open #xFF :peek ((8 isa.z80::z80-rec-peek8))
                   :rom-p isa.z80::z80-rec-code-p :for ((isa.z80::z80-bus)))
  (cart #x0000 #xC000 :rom +cart+ :wraps *cart-size* :when (> *cart-size* 0))
  (ram  #xC000 #x4000 :ram +ram+ :mirror #x400))

(defun sg1000-update-irq ()
  (setf (z80-irq *cpu*) (tms-irq-p))
  nil)

;; 80h-BFh is the video chip (odd = status and control), C0h-FFh the 8255's four registers
(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (psg (:decode #xC0 #x40) :write (sn-write v))
  (vdp-data (:decode #xC1 #x80) :read (tms-read-data) :write (tms-write-data v))
  (vdp-ctrl (:decode #xC1 #x81) :read (tms-read-status) :write (tms-write-ctrl v) :after (sg1000-update-irq))
  (ppi (:decode #xC0 #xC0) :read (ppi-read (logand off 3)) :write (ppi-write (logand off 3) v)))
