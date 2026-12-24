;;;; z80bus.lisp - Neo Geo Z80 sound CPU (4 MHz): M1 ROM banking, 2 KiB RAM, 68000 sound latch, YM2610.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#4131): a device's registers decoded by a case. Wanted: DEFDEVREG (src/core/devreg.lisp).
;;;;
;;;; Z80 memory map:
;;;;   0000h-7FFFh  M1 ROM fixed 32 KiB
;;;;   8000h-BFFFh  16 KiB switchable bank 0 (port 0Bh)
;;;;   C000h-DFFFh  8 KiB switchable bank 1 (port 0Ah)
;;;;   E000h-EFFFh  4 KiB switchable bank 2 (port 09h)
;;;;   F000h-F7FFh  2 KiB switchable bank 3 (port 08h)
;;;;   F800h-FFFFh  2 KiB Z80 RAM
;;;;
;;;; Z80 I/O ports:
;;;;   R 00h        read 68000 sound command (*SOUND-CMD*), clear NMI
;;;;   W 0Ch        write sound reply to 68000 (*SOUND-REPLY*)
;;;;   R/W 04h-07h  YM2610's four ports ([MAME] src/mame/snk/neogeo.cpp:1798); its IRQ is the Z80's
;;;;   W 08h / 18h  enable / disable Z80 NMI
;;;;   R 08h-0Bh    select ROM banks from high byte of port address (B register)

(in-package :sys.neogeo)

(declaim (type u64 *z80-master*)
         (type u8 *sound-cmd* *sound-reply* *z80-nmi-en*
               *z80-bank0* *z80-bank1* *z80-bank2* *z80-bank3*))

(defparameter *z80-master* 0)
(defparameter *sound-cmd* 0)
(defparameter *sound-reply* 0)
(defparameter *z80-nmi-en* 1)
(defparameter *z80-bank0* 2)            ; default linear mapping: 8000h -> bank 2 (16 KiB)
(defparameter *z80-bank1* 6)            ; C000h -> bank 6 (8 KiB)
(defparameter *z80-bank2* 14)           ; E000h -> bank 14 (4 KiB)
(defparameter *z80-bank3* 30)           ; F000h -> bank 30 (2 KiB)

(defun z80-power-on ()
  (z80-reset *z80*)
  (setq *z80-master* 0 *z80-insns* 0 *sound-cmd* 0 *sound-reply* 0
        *z80-nmi-en* 1
        *z80-bank0* 2 *z80-bank1* 6 *z80-bank2* 14 *z80-bank3* 30)
  (dotimes (i #x800) (mem-write 8 (+ +zram+ i) 0))
  nil)

(defun z80-send-command (v)
  "68000 wrote V to REG_SOUND (320000h): catch up Z80, latch command and pulse NMI"
  (declare (type u8 v))
  (z80-catch-up)
  (setq *sound-cmd* v)
  (when (= *z80-nmi-en* 1)
    (setf (z80-nmi *z80*) 1))
  nil)

(defun z80-catch-up ()
  "run the 4 MHz Z80 and the YM2610 up to *NOW*; without an M1 ROM, the chip alone"
  (if (= *mrom-size* 0)
      (progn (neogeo-audio-advance (wrap 32 (- *now* *z80-master*)))
             (setq *z80-master* *now*))
      (let ((cpu *z80*) (target *now*))
        (declare (type z80 cpu) (type u64 target))
        (loop while (< *z80-master* target) do
          (setf (z80-irq cpu) (ym2610-irq-p))
          (let ((before (z80-cycles cpu)))
            (declare (type u64 before))
            (z80-step cpu)
            (let ((dt (wrap 32 (* (- (z80-cycles cpu) before) +z80-clocks+))))
              (declare (type u32 dt))
              (setq *z80-insns* (wrap 64 (+ *z80-insns* 1))
                    *z80-master* (+ *z80-master* dt))
              (neogeo-audio-advance dt))))))
  nil)

(defun z80-mrom-read (off)
  (declare (type u32 off))
  (if (and (> *mrom-size* 0) (< off *mrom-size*))
      (mem-read 8 (+ +mrom+ off))
      (if (> *mrom-size* 0) (mem-read 8 (+ +mrom+ (mod off *mrom-size*))) #x76))) ; HALT when empty

;;; ---- the YM2610's sample ROMs (redefining src/dev/audio/ym2610/ym2610.lisp) ----------------------

(defun dev.audio.ym2610::ym2610-adpcma-read (addr)
  (declare (type u32 addr))
  (if (< addr *adpcma-size*)
      (mem-read 8 (+ +adpcma+ addr))
      0))

(defun dev.audio.ym2610::ym2610-adpcmb-read (addr)
  (declare (type u32 addr))
  (cond ((= *adpcmb-size* 0) (ym2610-adpcma-read addr))
        ((< addr *adpcmb-size*) (mem-read 8 (+ +adpcmb+ addr)))
        (t 0)))

;;; ---- Z80 bus callbacks (redefining src/isa/z80/bus.lisp) -------------------------------------

(defun z80-bus-read8 (a)
  (declare (type u32 a))
  (let ((z (logand a #xFFFF)))
    (declare (type u32 z))
    (cond ((< z #x8000) (z80-mrom-read z))
          ((< z #xC000) (z80-mrom-read (+ (* *z80-bank0* #x4000) (logand z #x3FFF))))
          ((< z #xE000) (z80-mrom-read (+ (* *z80-bank1* #x2000) (logand z #x1FFF))))
          ((< z #xF000) (z80-mrom-read (+ (* *z80-bank2* #x1000) (logand z #x0FFF))))
          ((< z #xF800) (z80-mrom-read (+ (* *z80-bank3* #x0800) (logand z #x07FF))))
          (t (mem-read 8 (+ +zram+ (logand z #x7FF)))))))

(defun z80-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (let ((z (logand a #xFFFF)))
    (declare (type u32 z))
    (when (>= z #xF800)
      (mem-write 8 (+ +zram+ (logand z #x7FF)) v)))
  nil)

(defun z80-io-read8 (port)
  (declare (type u32 port))
  (let ((lo (logand port #xFF))
        (hi (logand (ash port -8) #xFF)))
    (declare (type u8 lo hi))
    (case lo
      (#x00 (setf (z80-nmi *z80*) 0) *sound-cmd*)
      ((#x04 #x05 #x06 #x07) (ym2610-read (- lo 4)))
      (#x08 (setq *z80-bank3* (logand hi #xFF)) 0)
      (#x09 (setq *z80-bank2* (logand hi #x7F)) 0)
      (#x0A (setq *z80-bank1* (logand hi #x3F)) 0)
      (#x0B (setq *z80-bank0* (logand hi #x1F)) 0)
      (t #xFF))))

(defun z80-io-write8 (port v)
  (declare (type u32 port) (type u8 v))
  (let ((lo (logand port #xFF)))
    (declare (type u8 lo))
    (case lo
      (#x00 (setq *sound-cmd* 0))
      ((#x04 #x05 #x06 #x07)
       (ym2610-write (- lo 4) v)
       (setf (z80-irq *z80*) (ym2610-irq-p)))
      (#x08 (setq *z80-nmi-en* 1))
      (#x0C (setq *sound-reply* v))
      (#x18 (setq *z80-nmi-en* 0))
      (t nil)))
  nil)
