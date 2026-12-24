;;;; mem.lisp - Namco Z80 arcade board memory map, WSG, sprite regs, inputs & Z80 bus hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pacman)

(declaim (type u8 *irq-en* *irq-vec* *in0* *in1* *dip*))
(defparameter *irq-en* 0)
(defparameter *irq-vec* 0)
(defparameter *in0* #xFF)
(defparameter *in1* #xFF)
(defparameter *dip* #xC9)

(defun pac-mem-power-on ()
  (dotimes (i 16) (setf (aref *spr-pos* i) 0))
  (setq *irq-en* 0 *irq-vec* 0 *flip-screen* 0 *in0* #xFF *in1* #xFF *dip* #xC9)
  nil)

(defun pac-pad-set (player mask)
  "map generic host pad MASK (4=Up, 5=Down, 6=Left, 7=Right, 0=Start1/Coin) to active-low IN0/IN1"
  (declare (type u8 player) (type u16 mask))
  (if (= (logand player 1) 0)
      (let ((v #xFF) (v1 #xFF))
        (declare (type u8 v v1))
        (when (logbitp 4 mask) (setq v (logand v #xFE))) ; Up
        (when (logbitp 6 mask) (setq v (logand v #xFD))) ; Left
        (when (logbitp 7 mask) (setq v (logand v #xFB))) ; Right
        (when (logbitp 5 mask) (setq v (logand v #xF7))) ; Down
        (when (logbitp 0 mask) (setq v (logand v #xDF))) ; Coin 1
        (when (logbitp 1 mask) (setq v1 (logand v1 #xDF))) ; Start 1
        (setq *in0* v *in1* v1))
      nil)
  nil)

;;; ---- Z80 bus (redefining src/isa/z80/bus.lisp) -------------------------------------------------

(defun pac-irq-latch (v)
  "the interrupt enable latch takes V: cleared, it drops a waiting request"
  (declare (type u8 v))
  (setq *irq-en* v)
  (when (= v 0) (setf (z80-irq *cpu*) 0))
  nil)

;; A15 is not decoded on Namco Z80 board
(defbusmap pac (:bits 15 :sizes (8) :open #xFF :for ((isa.z80::z80-bus))
                :peek ((8 isa.z80::z80-rec-peek8)) :rom-p isa.z80::z80-rec-code-p)
  (rom    #x0000 #x4000 :rom +prom+ :wraps *prom-size* :when (> *prom-size* 0))
  (vram   #x4000 #x400 :ram +vram+)
  (cram   #x4400 #x400 :ram +cram+)
  (ram    #x4C00 #x400 :ram +ram+)
  (in0    #x5000 #x40 :value *in0* :access :ro)
  (in1    #x5040 #x40 :value *in1* :access :ro)
  (dip    #x5080 #x40 :value *dip* :access :ro)
  (irq-en #x5000 1 :write (pac-irq-latch (logand v 1)))
  (sound  #x5001 1 :write (wsg-set-enable (logand v 1)))
  (flip   #x5003 1 :value *flip-screen* :store-mask 1 :access :wo)
  (wsg    #x5040 #x20 :write (wsg-write off v))
  (sprite #x5060 #x10 :value (aref *spr-pos* off) :access :wo))

;; OUT (00h), A latches the Z80 IM 2 VBlank interrupt vector byte
(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (vector 0 1 :value *irq-vec* :access :wo :after-write (setf (z80-ivec *cpu*) v)))
