;;;; sound.lisp - Sega System 16B Z80 sound CPU subsystem (YM2151 OPM + 68k command latch).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Z80 sound CPU (4 MHz):
;;;;   0000h-7FFFh  Sound Program ROM (32 KiB)
;;;;   8000h-BFFFh  Banked Sound ROM (16 KiB)
;;;;   E800h        68000 -> Z80 sound command latch (read)
;;;;   F800h-FFFFh  2 KiB Z80 Sound RAM
;;;;   I/O ports:
;;;;     00h / 01h  YM2151 OPM address / data+status
;;;;     E8h        Sound command latch (read)

(in-package :sys.segas16)

(declaim (type u8 *sound-cmd* *sound-nmi* *sound-bank*)
         (type u64 *z80-now*))

(defparameter *sound-cmd* 0)
(defparameter *sound-nmi* 0)
(defparameter *sound-bank* 0)
(defparameter *z80-now* 0)

(defun z80-power-on ()
  (dotimes (i #x800) (mem-write 8 (+ +zram+ i) 0))
  (setq *sound-cmd* 0 *sound-nmi* 0 *sound-bank* 0 *z80-now* 0)
  (z80-reset *z80*)
  (setf (z80-sp *z80*) #xFFF0)
  nil)

;;; ---- Z80 bus and ports (redefining src/isa/z80/bus.lisp) ---------------------------------------

(defbusmap isa.z80::z80-bus (:bits 16 :sizes (8) :open #xFF)
  (rom     #x0000 #x8000 :rom +srom+ :wraps *srom-size* :when (> *srom-size* 0))
  (no-rom  #x0000 #x8000 :read #x76)    ; HALT if no sound ROM is loaded
  (banked  #x8000 #x4000 :rom +srom+ :from (* (the u32 *sound-bank*) #x4000) :wraps *srom-size* :when (> *srom-size* 0))
  (no-bank #x8000 #x4000 :read #x76)
  (command #xE800 1 :value *sound-cmd* :access :ro)
  (zram    #xF800 #x0800 :ram +zram+))

(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (opm-adr #x00 1 :read (ym2151-read-status) :write (ym2151-write-addr v))
  (opm-dat #x01 1 :read (ym2151-read-status) :write (ym2151-write-data v))
  (bank    #xE0 1 :value *sound-bank* :store-mask 7 :access :wo)
  (command #xE8 1 :value *sound-cmd* :access :ro))

(defun z80-catch-up ()
  "advance the 4 MHz Z80 sound CPU and YM2151 audio up to master clock *now*"
  (when (> *now* *z80-now*)
    (let ((delta (the u32 (- *now* *z80-now*))))
      (declare (type u32 delta))
      (s16-audio-advance delta)
      (setf (z80-irq *z80*) (ym2151-irq-p))
      (when (> *srom-size* 0)
        (let ((z *z80*))
          (declare (type z80 z))
          (loop while (< *z80-now* *now*) do
            (let ((c0 (z80-cycles z)))
              (declare (type u64 c0))
              (z80-step z)
              (when (= (z80-nmi z) 1) (setf (z80-nmi z) 0))
              (let ((dt (max 4 (the u32 (- (z80-cycles z) c0)))))
                (declare (type u32 dt))
                (setq *z80-insns* (wrap 64 (+ *z80-insns* 1))
                      *z80-now* (+ *z80-now* (* dt +z80-clocks+))))))))
      (setq *z80-now* *now*)))
  nil)
