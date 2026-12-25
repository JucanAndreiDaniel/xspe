;;;; mem.lisp - C64 PLA memory banking ($0000/$0001 port), Color RAM and 6502 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Effective 6510 port bits 2..0 (CHAREN:HIRAM:LORAM) select ROM/I/O vs RAM:
;;;;   $A000-$BFFF  BASIC ROM when LORAM=1 & HIRAM=1 (and loaded), else RAM
;;;;   $D000-$DFFF  RAM when LORAM=0 & HIRAM=0; else I/O (VIC/SID/Color/CIA1/CIA2)
;;;;                when CHAREN=1; else Character ROM (+CHARGEN+) when CHAREN=0
;;;;   $E000-$FFFF  KERNAL ROM when HIRAM=1 (and loaded), else RAM
;;;; Writes to ROM regions always write through to underlying 64 KiB RAM.

(in-package :sys.c64)

(defun c64-update-irq ()
  "drive CPU IRQ from VIC-II and CIA1"
  (setf (m6502-irq *cpu*)
        (if (or (= (vic-irq-active-p) 1) (= (cia-irq-out *cia1*) 1)) 1 0))
  nil)

(defun c64-pla-bits ()
  "effective 6510 port bits 2..0 (CHAREN:HIRAM:LORAM)"
  (let* ((cpu *cpu*)
         (ddr (m6502-ddr cpu))
         (eff (logior (logand (m6502-por cpu) ddr)
                      (logand (m6502-pin cpu) (wrap 8 (lognot ddr))))))
    (declare (type u8 ddr eff))
    (logand eff 7)))

(defun c64-tick-cycle ()
  (setq *cycles* (+ *cycles* 1))
  (cia-tick)
  (vic-tick)
  (c64-audio-tick)
  nil)

(defun c64-cram-write (off v)
  (declare (type u32 off) (type u8 v))
  (mem-write 8 (+ +cram+ off) (logand v #x0F))
  (mark-picture-page *vic-cram-marks* 64 off)
  nil)

(defun c64-cia2-write (off v)
  (declare (type u32 off) (type u8 v))
  (cia-write *cia2* off v 1)
  (when (or (= off 0) (= off 2))
    (vic-mark-all-vmem))
  nil)

;;; ---- the 6502 bus -----------------------------------------------------------------------------

;; (c64-pla-bits) over 4 is the I/O space at D000h, else LORAM or HIRAM set is the character ROM there
(defbusmap c64 (:bits 16 :sizes (8) :open #xFF :peek ((8 c64-peek8) (8 isa.m6502::m6502-bus-peek8))
                :for ((isa.m6502::m6502-bus :before (c64-tick-cycle))))
  (basic   #xA000 #x2000 :rom +basic+ :when (and (= (logand (c64-pla-bits) 3) 3) (> *basic-size* 0)))
  (vic     #xD000 #x400  :mirror #x40 :read (vic-read off) :write (vic-write off v) :quiet t :when (> (c64-pla-bits) 4))
  (sid     #xD400 #x400  :mirror #x20 :read (sid-read off) :write (sid-write off v) :when (> (c64-pla-bits) 4))
  ;; the colour RAM has four bits
  (cram    #xD800 #x400  :read (logior #xF0 (logand (mem-read 8 (+ +cram+ off)) #x0F))
                         :write (c64-cram-write off v)
                         :quiet t :when (> (c64-pla-bits) 4))
  (cia1    #xDC00 #x100  :mirror #x10 :read (cia-read *cia1* off 0) :write (cia-write *cia1* off v 0)
                         :when (> (c64-pla-bits) 4))
  (cia2    #xDD00 #x100  :mirror #x10 :read (cia-read *cia2* off 1) :write (c64-cia2-write off v)
                         :when (> (c64-pla-bits) 4))
  (io-gap  #xDE00 #x200  :read #xFF :write :ignored :when (> (c64-pla-bits) 4))
  (chargen #xD000 #x1000 :rom +chargen+ :when (/= (logand (c64-pla-bits) 3) 0))
  (kernal  #xE000 #x2000 :rom +kernal+ :when (and (logbitp 1 (c64-pla-bits)) (> *kernal-size* 0)))
  ;; a write to a ROM goes through to the RAM under it
  (vmarks  #x0000 #x10000 :write (mark-picture-page *vic-vmem-marks* 256 (logand a #x3FFF)) :also t)
  (ram     #x0000 #x10000 :ram +ram+))
