;;;; mem.lisp - C64 PLA memory banking ($0000/$0001 port), Color RAM and 6502 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#1259): this machine's bus, its regions tested in code. Wanted: DEFBUSMAP.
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

(defun io-read8 (a)
  "read $D000-$DFFF I/O space"
  (declare (type u16 a))
  (cond ((< a #xD400) (vic-read (logand a #x3F)))
        ((< a #xD800) (sid-read (logand a #x1F)))
        ((< a #xDC00) (logior #xF0 (logand (mem-read 8 (+ +cram+ (logand a #x3FF))) #x0F)))
        ((< a #xDD00) (cia-read *cia1* (logand a #x0F) 0))
        ((< a #xDE00) (cia-read *cia2* (logand a #x0F) 1))
        (t #xFF)))

(defun io-write8 (a v)
  "write $D000-$DFFF I/O space"
  (declare (type u16 a) (type u8 v))
  (cond ((< a #xD400) (vic-write (logand a #x3F) v))
        ((< a #xD800) (sid-write (logand a #x1F) v))
        ((< a #xDC00) (mem-write 8 (+ +cram+ (logand a #x3FF)) (logand v #x0F)))
        ((< a #xDD00) (cia-write *cia1* (logand a #x0F) v 0))
        ((< a #xDE00) (cia-write *cia2* (logand a #x0F) v 1))
        (t nil))
  nil)

(defun c64-read8 (a)
  (declare (type u16 a))
  (let ((bank (c64-pla-bits)))
    (declare (type u8 bank))
    (cond ((and (>= a #xA000) (< a #xC000) (= (logand bank 3) 3) (> *basic-size* 0))
           (mem-read 8 (+ +basic+ (- a #xA000))))
          ((and (>= a #xD000) (< a #xE000) (/= (logand bank 3) 0))
           (if (logbitp 2 bank)
               (io-read8 a)
               (mem-read 8 (+ +chargen+ (- a #xD000)))))
          ((and (>= a #xE000) (logbitp 1 bank) (> *kernal-size* 0))
           (mem-read 8 (+ +kernal+ (- a #xE000))))
          (t (mem-read 8 (+ +ram+ a))))))

(defun c64-write8 (a v)
  (declare (type u16 a) (type u8 v))
  (let ((bank (c64-pla-bits)))
    (declare (type u8 bank))
    (if (and (>= a #xD000) (< a #xE000) (/= (logand bank 3) 0) (logbitp 2 bank))
        (io-write8 a v)
        (mem-write 8 (+ +ram+ a) v)))
  nil)

(defun c64-peek8 (a)
  "side-effect-free read for 6502 decoder look-ahead and --peek"
  (declare (type u16 a))
  (let ((bank (c64-pla-bits)))
    (declare (type u8 bank))
    (cond ((and (>= a #xA000) (< a #xC000) (= (logand bank 3) 3) (> *basic-size* 0))
           (mem-read 8 (+ +basic+ (- a #xA000))))
          ((and (>= a #xD000) (< a #xE000) (/= (logand bank 3) 0))
           (if (logbitp 2 bank)
               (cond ((< a #xD400) (vic-read (logand a #x3F)))
                     ((and (>= a #xD800) (< a #xDC00))
                      (logior #xF0 (logand (mem-read 8 (+ +cram+ (logand a #x3FF))) #x0F)))
                     (t #xFF))
               (mem-read 8 (+ +chargen+ (- a #xD000)))))
          ((and (>= a #xE000) (logbitp 1 bank) (> *kernal-size* 0))
           (mem-read 8 (+ +kernal+ (- a #xE000))))
          (t (mem-read 8 (+ +ram+ a))))))

(defun c64-tick-cycle ()
  (setq *cycles* (+ *cycles* 1))
  (cia-tick)
  (vic-tick)
  (c64-audio-tick)
  nil)

;;; ---- 6502 bus callbacks (redefining src/isa/m6502/bus.lisp) ----------------------------------

(defun m6502-bus-read8 (a)
  (declare (type u32 a))
  (c64-tick-cycle)
  (c64-read8 (logand a #xFFFF)))

(defun m6502-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (c64-tick-cycle)
  (c64-write8 (logand a #xFFFF) v)
  nil)

(defun m6502-bus-peek8 (a)
  (declare (type u32 a))
  (c64-peek8 (logand a #xFFFF)))
