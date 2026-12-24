;;;; mem.lisp - Odyssey 2 Intel 8048 Harvard bus: BIOS/cart banking, VDC & 128 B XRAM, keyboard.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.odyssey2)

;;; ---- MCS-48 Harvard bus (src/isa/mcs48/bus.lisp): three spaces ----------------------------------

;; the program space is the first 4 KiB; the monitor (main.lisp) sees the RAM and the video chip past it
(defbusmap o2 (:bits 16 :sizes (8) :access :ro :open 0 :peek (8) :for ((isa.mcs48::mcs48-rom :bits 12)))
  (bios #x0000 #x400 :rom +bios-rom+)
  (cart #x0400 #xC00 :rom +cart-rom+ :from (* (logand *rom-bank* 3) #x800) :wraps *rom-size* :when (> *rom-size* 0))
  (xram #x2000 #x080 :ram +xram+ :share 1)
  (vdc  #x2100 #x100 :value (aref *vdc-regs* off) :share 1))

;; P1's bits 3 and 4 select the chips, low: both at once take a write, and the video chip gives the read
(defbusmap isa.mcs48::mcs48-xram (:bits 8 :sizes (8) :open #xFF)
  (vdc  #x00 #x100 :read (o2-vdc-read off) :write (o2-vdc-write off v) :also t :when (not (logbitp 3 *p1-latch*)))
  (xram #x00 #x100 :ram +xram+ :mirror #x80 :when (not (logbitp 4 *p1-latch*))))

(defbusmap isa.mcs48::mcs48-io (:bits 8 :sizes (8) :open #xFF)
  (p1 1 1 :value *p1-latch* :after-write (setq *rom-bank* (logand (logxor v #xFF) 3)))
  ;; no keys pressed (active-low columns = 1)
  (p2 2 1 :value *p2-latch* :read (logior (logand *p2-latch* #x1F) #xE0)))
