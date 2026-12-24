;;;; mem.lisp - Midway 8080 memory map, 16-bit barrel shifter, inputs, sound & watchdog I/O.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Memory map:
;;;;   0000h-1FFFh   8 KiB Program ROM (read-only)
;;;;   2000h-23FFh   1 KiB Work RAM
;;;;   2400h-3FFFh   7 KiB 1-bpp Video RAM (256x224)
;;;;   4000h-5FFFh   Mirror of 2000h-3FFFh RAM/VRAM
;;;;
;;;; I/O ports:
;;;;   R 0  test/DIP port (default 0Eh)
;;;;   R 1  Player 1 controls + coin/start (bit 3 always 1)
;;;;   R 2  Player 2 controls + DIP switches
;;;;   R 3  16-bit barrel shifter result: (shift_reg >> (8 - shift_off)) & FFh
;;;;   W 2  barrel shifter offset (bits 2..0)
;;;;   W 3  discrete sound trigger bank 1
;;;;   W 4  barrel shifter data shift-in: shift_reg = (v << 8) | (shift_reg >> 8)
;;;;   W 5  discrete sound trigger bank 2
;;;;   W 6  watchdog kick

(in-package :sys.midway8080)

(declaim (type u8 *port0* *port1* *port2* *dip-switches*))

(defparameter *port0* #x0E)
(defparameter *port1* #x08)             ; bit 3 fixed 1
(defparameter *port2* #x00)
(defparameter *dip-switches* #x00)

(defun mw-io-power-on ()
  (setq *shift-reg* 0 *shift-off* 0 *watchdog-kicks* 0
        *port0* #x0E *port1* #x08 *port2* *dip-switches*)
  nil)

(defun mw-dip-set (dips)
  "set board DIP switch bits (bits 0, 1, 3, 7 of input port 2)"
  (declare (type u8 dips))
  (setq *dip-switches* (logand dips #x8B)
        *port2* (logior (logand *port2* #x74) *dip-switches*))
  nil)

(defun mw-pad-set (player mask)
  "map host pad MASK (0=Fire, 2=Select/Coin, 3=Start, 6=Left, 7=Right) to Midway 8080 ports 1/2"
  (declare (type u8 player) (type u16 mask))
  (if (= (logand player 1) 0)
      (let ((p1 #x08))
        (declare (type u8 p1))
        (when (logbitp 2 mask) (setq p1 (logior p1 #x01))) ; Coin
        (when (logbitp 3 mask) (setq p1 (logior p1 #x04))) ; 1P Start
        (when (logbitp 0 mask) (setq p1 (logior p1 #x10))) ; 1P Fire
        (when (logbitp 6 mask) (setq p1 (logior p1 #x20))) ; 1P Left
        (when (logbitp 7 mask) (setq p1 (logior p1 #x40))) ; 1P Right
        (setq *port1* p1))
      (let ((p2 *dip-switches*))
        (declare (type u8 p2))
        (when (logbitp 3 mask) (setq *port1* (logior *port1* #x02))) ; 2P Start
        (when (logbitp 0 mask) (setq p2 (logior p2 #x10))) ; 2P Fire
        (when (logbitp 6 mask) (setq p2 (logior p2 #x20))) ; 2P Left
        (when (logbitp 7 mask) (setq p2 (logior p2 #x40))) ; 2P Right
        (setq *port2* p2)))
  nil)

;;; ---- Z80/8080 bus (redefining src/isa/z80/bus.lisp) ------------------------------------------

(defbusmap mw (:bits 16 :sizes (8) :open #xFF :peek (8 (8 isa.z80::z80-rec-peek8)) :for ((isa.z80::z80-bus))
               :rom-p isa.z80::z80-rec-code-p)
  (rom #x0000 #x2000 :rom +rom+)
  (ram #x2000 #x4000 :ram +ram+ :mirror #x2000))

(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (port0 0 1 :value *port0* :access :ro)
  (port1 1 1 :value *port1* :access :ro)
  (port2 2 1 :value *port2* :access :ro)
  (shift-offset 2 1 :value *shift-off* :store-mask 7 :access :wo)
  (shift-result 3 1 :read (logand (ash *shift-reg* (- (- 8 *shift-off*))) #xFF))
  (sound1 3 1 :value *sound1* :access :wo)
  (shift-data 4 1 :write (setq *shift-reg* (logior (ash v 8) (ash *shift-reg* -8))))
  (sound2 5 1 :value *sound2* :access :wo)
  (watchdog 6 1 :write (setq *watchdog-kicks* (wrap 64 (+ *watchdog-kicks* 1)))))
