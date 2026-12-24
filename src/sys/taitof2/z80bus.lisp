;;;; z80bus.lisp - Taito F2 4 MHz Z80 sound CPU, YM2610 OPNB & TC0140SYT latch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Z80 memory map:
;;;;   0000h-3FFFh  Fixed 16 KiB Sound ROM
;;;;   4000h-7FFFh  Banked 16 KiB Sound ROM (bank reg at F200h)
;;;;   C000h-DFFFh  8 KiB Z80 Sound RAM
;;;;   E000h-E003h  Yamaha YM2610 OPNB 4-port interface
;;;;   E200h-E201h  TC0140SYT sound latch (E200h=cmd/addr, E201h=data/status)

(in-package :sys.taitof2)

(declaim (type u64 *z80-master*)
         (type u8 *sound-cmd* *sound-stat* *z80-bank*))

(defparameter *z80-master* 0)
(defparameter *sound-cmd* 0)
(defparameter *sound-stat* 0)
(defparameter *z80-bank* 0)

(defun z80-power-on ()
  (z80-reset *z80*)
  (setq *z80-master* 0 *z80-insns* 0 *sound-cmd* 0 *sound-stat* 0 *z80-bank* 0)
  (dotimes (i #x2000) (mem-write 8 (+ +zram+ i) 0))
  nil)

(defun z80-catch-up ()
  (if (= *srom-size* 0)
      (setq *z80-master* *now*)
      (let ((cpu *z80*) (target *now*))
        (declare (type z80 cpu) (type u64 target))
        (loop while (< *z80-master* target) do
          (setf (z80-irq cpu) (ym2610-irq-p))
          (let ((before (z80-cycles cpu)))
            (declare (type u64 before))
            (z80-step cpu)
            (setq *z80-insns* (wrap 64 (+ *z80-insns* 1))
                  *z80-master* (+ *z80-master* (* (max 4 (- (z80-cycles cpu) before)) +z80-clocks+)))))))
  nil)

(defun z80-srom-read (off)
  (declare (type u32 off))
  (if (> *srom-size* 0)
      (mem-read 8 (+ +srom+ (mod off *srom-size*)))
      #x76))

;;; ---- YM2610 ADPCM ROM Callbacks (redefining src/dev/audio/ym2610/ym2610.lisp) -------------------------

(defun dev.audio.ym2610::ym2610-adpcma-read (addr)
  (declare (type u32 addr))
  (if (> *adpcma-size* 0)
      (mem-read 8 (+ +adpcma+ (mod addr *adpcma-size*)))
      0))

(defun dev.audio.ym2610::ym2610-adpcmb-read (addr)
  (declare (type u32 addr))
  (if (> *adpcmb-size* 0)
      (mem-read 8 (+ +adpcmb+ (mod addr *adpcmb-size*)))
      0))

;;; ---- Z80 bus (redefining src/isa/z80/bus.lisp) -------------------------------------------------

(defbusmap isa.z80::z80-bus (:bits 16 :sizes (8) :open #xFF)
  (rom     #x0000 #x4000 :read (z80-srom-read off))
  (banked  #x4000 #x4000 :read (z80-srom-read (+ #x4000 (* *z80-bank* #x4000) off)))
  (zram    #xC000 #x2000 :ram +zram+)
  (opnb    #xE000 4 :read (ym2610-read off) :write (ym2610-write off v)
                    :after-write (setf (z80-irq *z80*) (ym2610-irq-p)))
  (command #xE200 1 :value *sound-cmd* :access :ro)
  (status  #xE201 1 :value *sound-stat*)
  (bank    #xF200 1 :value *z80-bank* :store-mask 3 :access :wo))

(defun isa.z80::z80-io-read8 (port)
  (declare (type u32 port) (ignore port))
  #xFF)

(defun isa.z80::z80-io-write8 (port v)
  (declare (type u32 port) (type u8 v) (ignore port v))
  nil)
