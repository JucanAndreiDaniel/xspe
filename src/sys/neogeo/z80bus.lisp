;;;; z80bus.lisp - Neo Geo Z80 sound CPU (4 MHz): M1 ROM banking, 2 KiB RAM, 68000 sound latch, YM2610.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

(declaim (type u64 *z80-master*)
         (type u8 *z80-nmi-en* *z80-bank0* *z80-bank1* *z80-bank2* *z80-bank3*))

(defparameter *z80-master* 0)
(defparameter *z80-nmi-en* 1)
(defparameter *z80-bank0* 2)            ; default linear mapping: 8000h -> bank 2 (16 KiB)
(defparameter *z80-bank1* 6)            ; C000h -> bank 6 (8 KiB)
(defparameter *z80-bank2* 14)           ; E000h -> bank 14 (4 KiB)
(defparameter *z80-bank3* 30)           ; F000h -> bank 30 (2 KiB)

;; the Z80's ports, the low byte of the port address
(defdevice z80-ports :size #x100 :width 8 :rest #xFF)
(defdevreg z80-ports command #x00 :var *sound-cmd*       ; a read takes the NMI back, a write clears it
  :read (progn (setf (z80-nmi *z80*) 0) *sound-cmd*) :read-acts t :write ((setq *sound-cmd* 0)))
(defdevreg z80-ports ym2610 (#x04 :count 4) :keep 0 :read (ym2610-read i) :moves t     ; [MAME] src/mame/snk/neogeo.cpp:1798
  :write ((ym2610-write i v) (setf (z80-irq *z80*) (ym2610-irq-p))))
;; a read of 08h-0Bh chooses a ROM bank by the port address's high byte; a write of 08h lets the NMI through
(defdevreg z80-ports bank3   #x08 :access :ro :read (progn (setq *z80-bank3* (logand (ash off -8) #xFF)) 0) :read-acts t
  :write ((setq *z80-nmi-en* 1)))
(defdevreg z80-ports bank2   #x09 :access :ro :read (progn (setq *z80-bank2* (logand (ash off -8) #x7F)) 0) :read-acts t)
(defdevreg z80-ports bank1   #x0A :access :ro :read (progn (setq *z80-bank1* (logand (ash off -8) #x3F)) 0) :read-acts t)
(defdevreg z80-ports bank0   #x0B :access :ro :read (progn (setq *z80-bank0* (logand (ash off -8) #x1F)) 0) :read-acts t)
(defdevreg z80-ports reply   #x0C :access :wo :var *sound-reply*)
(defdevreg z80-ports nmi-off #x18 :access :wo :place *z80-nmi-en* :write ((setq *z80-nmi-en* 0)))
(define-device-access z80-ports :read z80-port-read :write z80-port-write)

(defun z80-power-on ()
  (z80-reset *z80*)
  (setq *z80-master* 0 *z80-insns* 0 *z80-nmi-en* 1
        *z80-bank0* 2 *z80-bank1* 6 *z80-bank2* 14 *z80-bank3* 30)
  (z80-ports-registers-reset)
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

;;; ---- the Z80's memory (src/isa/z80/bus.lisp): the sound ROM in five windows, four of them banked ----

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

;; without a sound ROM every fetch is HALT
(defbusmap ng-z80 (:bits 16 :sizes (8) :open #xFF :for ((isa.z80::z80-bus)))
  (ram   #xF800 #x0800 :ram +zram+)
  (none  #x0000 #xF800 :read #x76 :when (= *mrom-size* 0))
  (rom   #x0000 #x8000 :rom +mrom+ :wraps *mrom-size*)
  (bank0 #x8000 #x4000 :rom +mrom+ :from (* *z80-bank0* #x4000) :wraps *mrom-size*)
  (bank1 #xC000 #x2000 :rom +mrom+ :from (* *z80-bank1* #x2000) :wraps *mrom-size*)
  (bank2 #xE000 #x1000 :rom +mrom+ :from (* *z80-bank2* #x1000) :wraps *mrom-size*)
  (bank3 #xF000 #x0800 :rom +mrom+ :from (* *z80-bank3* #x0800) :wraps *mrom-size*))

;; the ports: a read of 08h to 0Bh takes a ROM bank from the port address's high byte (bank0 to bank3 above)
(defbusmap isa.z80::z80-io (:bits 16 :sizes (8) :open #xFF)
  (ports #x0000 #x10000 :read (z80-port-read off) :write (z80-port-write off v)))
