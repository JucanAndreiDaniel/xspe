;;;; bus.lisp - Nintendo Virtual Boy's 27-bit address bus, one table (DEFBUSMAP, src/core/busmap.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.vb)

;; the V810 aligns its halfwords and words. Its I/O space is the same one here (IN and OUT reach what LD and ST do).
;; The VSU and the hardware registers are 8 bits wide on D0-D7: a wider write gives them its low byte at the address, and
;; a wider read of the registers is one of each byte
(defbusmap vb (:bits 32 :mask #x07FFFFFF :sizes (8 16 32) :order :le :aligned t :peek (8 16 32)
               :default (:read 0 :write (setq *unmapped* (+ *unmapped* 1)))
               :for ((isa.v810::v810-bus) (isa.v810::v810-io)))
  (vip-8    #x00000000 #x01000000 :sizes (8) :read (vip-read8 a) :write (vip-write8 a v) :quiet t)
  (vip      #x00000000 #x01000000 :width 16 :read (vip-read16 a) :write (vip-write16 a v) :quiet t)
  (vsu      #x01000000 #x01000000 :write (vsu-write8 a (logand v #xFF)))
  (hw-write #x02000000 #x01000000 :write (hw-write8 a (logand v #xFF)))
  (hw       #x02000000 #x01000000 :width 8 :read (hw-read8 a) :quiet t)
  (nobody   #x03000000 #x02000000 :write :ignored)
  (wram     #x05000000 #x01000000 :ram +wram+ :mirror #x10000)
  (sram     #x06000000 #x01000000 :ram +sram+ :mirror #x10000)
  (rom      #x07000000 #x01000000 :rom +rom+ :wraps (+ *rom-mask* 1)))
