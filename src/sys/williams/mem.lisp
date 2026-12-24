;;;; mem.lisp - Williams 6809 memory map, dual MC6821 PIAs, palette, blitter, watchdog & bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.williams)

(defun wms-update-irq ()
  "wire PIA0 and PIA1 IRQA/IRQB lines to MC6809 IRQ"
  (setf (m6809-irq *cpu*)
        (if (or (= (pia-irq-p *pia0*) 1) (= (pia-irq-p *pia1*) 1)) 1 0))
  nil)

;;; ---- 6809 bus (src/isa/m6809) ------------------------------------------------------------------

(defun wms-watchdog-write (v)
  "the watchdog takes V: only 39h kicks it"
  (declare (type u8 v))
  (when (= v #x39)
    (setq *watchdog-kicks* (wrap 64 (+ *watchdog-kicks* 1))))
  nil)

;; The memory, which the CPU and the blitter share. The bank ROM lies over the RAM under it: a read gives the ROM, a
;; write goes to the RAM.
(defbusmap wms-memory (:bits 16 :sizes (8) :open 0 :peek (8))
  (bank     #x0000 #x9000 :rom +bank-rom+ :limit *bank-rom-size* :when (= *rom-bank* 1))
  (ram      #x0000 #xC000 :ram +ram+)
  (rom      #xD000 #x3000 :rom +rom+))

;; the blitter's side (video.lisp): it stores half-bytes, and reads 0 where the devices are
(defbusmap wms-blit (:bits 16 :sizes (8) :open 0)
  (store    #x0000 #xC000 :write (wms-blit-store (+ +ram+ off) v))
  (memory   #x0000 #x10000 :map wms-memory))

(defbusmap wms-bus (:bits 16 :sizes (8) :open #xFF :peek ((8 wms-peek8)) :for ((isa.m6809::m6809-bus)))
  (memory   #x0000 #xC000 :map wms-memory)
  (palette  #xC000 #x0010 :read (aref *pal-raw* off) :write (wms-pal-write off v) :quiet t)
  ;; a write to port B's data is the sound command too, while CRB bit 2 selects it over the direction
  (sound    #xC806 1 :write (pia-write *pia0* 2 v) :after-write (wms-sound-trigger v) :after (wms-update-irq)
            :when (logbitp 2 (pia-crb *pia0*)))
  (pia0     #xC804 4 :read (pia-read *pia0* off) :write (pia-write *pia0* off v) :after (wms-update-irq))
  (pia1     #xC80C 4 :read (pia-read *pia1* off) :write (pia-write *pia1* off v) :after (wms-update-irq))
  (rom-bank #xC900 1 :value *rom-bank* :store-mask 1 :access :wo)
  (blit-go  #xCA00 1 :write (wms-blitter-run v))
  (blit     #xCA00 8 :value (aref *blit-reg* off) :access :wo)
  (scanline #xCB00 #x0100 :read (logand *scanline* #xFC))
  (watchdog #xCBFF 1 :write (wms-watchdog-write v))
  (cmos     #xCC00 #x0400 :ram +cmos+)
  (rom      #xD000 #x3000 :map wms-memory))
