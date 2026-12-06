;;;; riot.lisp - the 6532 RIOT: 128 bytes of RAM, two I/O ports, the interval timer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An off-the-shelf 6532 [SPG PIA 1.0]. On the console it holds the RAM, the
;;;; two joystick ports and the console switches, and counts the CPU's cycles
;;;; for the program. RS is A9, and the chip is selected with CS1 high (A7)
;;;; and CS2 low (A12); A8, A10 and A11 reach nothing, and inside the chip A0
;;;; to A4 are decoded and A5, A6 are not [VCSFACTS riot.md; FSM]. So:
;;;;
;;;;   RAM     A12 0, A9 0, A7 1: 128 bytes at $0080, and again at $0180 (the
;;;;           stack page), $0480, $0580, $0880, $0980, $0C80, $0D80
;;;;   ports   A12 0, A9 1, A7 1, A2 0: $0280 SWCHA, $0281 SWACNT, $0282 SWCHB,
;;;;           $0283 SWBCNT, and each at +$08, +$10, +$18 and in every 128-byte
;;;;           block the chip selects
;;;;   timer   A12 0, A9 1, A7 1, A2 1: $0284 INTIM (A0 0), $0285 TIMINT (A0 1);
;;;;           A3 of the address sets or clears the timer's interrupt enable on
;;;;           every timer read and write; A4 1 writes an interval ($0294 TIM1T,
;;;;           $0295 TIM8T, $0296 TIM64T, $0297 T1024T, and +$08 with A3 1), and
;;;;           A4 0 writes PA7's edge control ($0284 negative, $0285 positive,
;;;;           A1 enabling the PA7 interrupt)
;;;;
;;;; The timer [MCS6532; SPG PIA 2; VCSFACTS riot.md]: the write loads the
;;;; count and its divider and clears the flag; the count drops on the cycle
;;;; after the write and then once every divider cycles; at 0 it flips to $FF,
;;;; sets the flag and falls once a cycle until a timer read or write re-arms
;;;; the divider. A read on the cycle the flag sets returns $FF and leaves the
;;;; flag. The IRQ pin is not connected on the console [FSM], so the flags are
;;;; what the program sees.
;;;;
;;;; Port A reads the pins [MCS6532]: an input pin with nothing driving it
;;;; reads 1 (a pull-up), and one its switch closes reads 0. An output pin
;;;; reads its output bit, unless the switch on it is closed, for the port
;;;; sources only a fraction of a milliamp and the joystick switches ground
;;;; the pins [VCSFACTS riot.md]. Port B reads its output register for the bits
;;;; it drives and the pins for the rest.
;;;;
;;;; What the console wires to the pins: the two joystick ports and the console
;;;; switches [FSM; SPG PIA 5]. Port A, left port (player 0): PA4 up, PA5 down,
;;;; PA6 left, PA7 right; right port (player 1): PA0 up, PA1 down, PA2 left,
;;;; PA3 right. A "0" in a bit is its switch closed. A paddle port reads its
;;;; two triggers on PA7 and PA6 (left) and PA3 and PA2 (right), and its pots
;;;; on the TIA's INPT0 to INPT3 (tia.lisp). Port B: PB0 Reset, PB1 Select,
;;;; PB3 Colour/B-W, PB6 and PB7 the players' difficulty (0 pressed, or at B).

(in-package :sys.a2600)

;;; ---- the pads: the console's wires, read from the platform once a frame -------------------------
;;; The host pad's digital buttons are lib/hosts.lisp's (the PS1's switch order,
;;; [PSXSPX]) and its sticks host-pad-axes's, a byte each 0..255 centred at
;;; #x80. The pad script (docs/run.md, "Scripted input") and the control mode
;;; speak these names, so a run with a script is the same every time. The
;;; machine's own globals are the wires the chips read; a test sets them
;;; directly.

(defconstant +pad-select+ #x01)
(defconstant +pad-start+ #x08)
(defconstant +pad-up+ #x10)
(defconstant +pad-right+ #x20)
(defconstant +pad-down+ #x40)
(defconstant +pad-left+ #x80)
(defconstant +pad-cross+ #x4000)
(defconstant +pad-circle+ #x2000)

;; the controllers: 0 a joystick, 1 paddles (an option, main.lisp)
(defconstant +ctrl-joy+ 0)
(defconstant +ctrl-paddle+ 1)

;; the directions a joystick's closed switches make, as the port A pins
(defconstant +joy-up+ 1)
(defconstant +joy-down+ 2)
(defconstant +joy-left+ 4)
(defconstant +joy-right+ 8)

(declaim (type u8 *ctrl-p0* *ctrl-p1*)
         (type (simple-array (unsigned-byte 8) (2)) *joy-port* *fire-pin*)
         (type (simple-array (unsigned-byte 8) (4)) *paddle-trig* *paddle-pos*))
(defparameter *ctrl-p0* +ctrl-joy+)   ; the left port
(defparameter *ctrl-p1* +ctrl-joy+)   ; the right port
(defparameter *joy-port* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
  "per port: +JOY-UP+ .. +JOY-RIGHT+ of the switch that is closed")
(defparameter *paddle-trig* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0)
  "per paddle: 1 when its trigger's switch is closed")
(defparameter *paddle-pos* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0)
  "per paddle: 0..255, the pot's place: the port charges at once at 0 and takes the full
   380 lines at 255")
(defparameter *fire-pin* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 1)
  "per port: 1 the fire button released, 0 pressed (INPT4 the left port's, INPT5 the right's)")

(defun joy-bits (state)
  "a joystick's closed switches as +JOY-UP+ .. +JOY-RIGHT+, from a host pad's buttons"
  (declare (type u64 state))
  (logior (if (logtest state +pad-up+) +joy-up+ 0)
          (if (logtest state +pad-down+) +joy-down+ 0)
          (if (logtest state +pad-left+) +joy-left+ 0)
          (if (logtest state +pad-right+) +joy-right+ 0)))

(defun paddle-axis (axes low)
  "a stick byte of host-pad-axes (LOW set for its low byte) as the pot's place: 255 at one end,
   0 at the other, 128 at the centre"
  (declare (type u32 axes) (type u8 low))
  (let ((b (if (= low 1) (logand axes #xFF) (logand (ash axes -8) #xFF))))
    (declare (type u32 b))
    (- 255 b)))

(defun read-pads ()
  "the platform's pads into the console's wires: at each frame's start, as the joystick ports
   are read once a frame in practice (the latch, tia.lisp, still works on the byte)"
  (let ((s0 (host-pad-state 0)) (s1 (host-pad-state 1))
        (a0 (host-pad-axes 0)) (a1 (host-pad-axes 1)))
    (declare (type u64 s0 s1) (type u32 a0 a1))
    ;; joysticks: the pad's directions and its fire button (INPT4 the left port's, INPT5 the right's)
    (setf (aref *joy-port* 0) (joy-bits s0)
          (aref *joy-port* 1) (joy-bits s1)
          (aref *paddle-trig* 0) (if (logtest s0 +pad-cross+) 1 0)
          (aref *paddle-trig* 1) (if (logtest s0 +pad-circle+) 1 0)
          (aref *paddle-trig* 2) (if (logtest s1 +pad-cross+) 1 0)
          (aref *paddle-trig* 3) (if (logtest s1 +pad-circle+) 1 0)
          (aref *paddle-pos* 0) (paddle-axis a0 0)
          (aref *paddle-pos* 1) (paddle-axis a0 1)
          (aref *paddle-pos* 2) (paddle-axis a1 0)
          (aref *paddle-pos* 3) (paddle-axis a1 1)
          (aref *fire-pin* 0) (if (logtest s0 +pad-cross+) 0 1)
          (aref *fire-pin* 1) (if (logtest s1 +pad-cross+) 0 1))
    (switch-pad s0)
    (tia-pins-update)
    nil))

;;; ---- the console switches -----------------------------------------------------------------------

(declaim (type u8 *sw-reset* *sw-select* *sw-colour* *sw-difficulty-p0* *sw-difficulty-p1*))
(defparameter *sw-reset* 1)           ; 0 pressed, 1 released (PB0)
(defparameter *sw-select* 1)          ; 0 pressed (PB1)
(defparameter *sw-colour* 1)          ; 0 B/W, 1 colour (PB3)
(defparameter *sw-difficulty-p0* 0)   ; 0 amateur (B), 1 pro (A) (PB6)
(defparameter *sw-difficulty-p1* 0)   ; PB7

(defun pb-drive ()
  "the port B pins the console grounds: a pressed switch, or a slide switch at B"
  (logior (if (= *sw-reset* 0) #x01 0)
          (if (= *sw-select* 0) #x02 0)
          (if (= *sw-colour* 0) #x08 0)
          (if (= *sw-difficulty-p0* 0) #x40 0)
          (if (= *sw-difficulty-p1* 0) #x80 0)))

;; the console switches the host pad drives while the run goes on: SELECT and RESET are
;; momentary (SPG PIA 4.1: "0 = switch pressed")
(defun switch-pad (state)
  "a host pad's SELECT and START bits into the console's momentary switches"
  (declare (type u64 state))
  (setq *sw-select* (if (logtest state +pad-select+) 0 1)
        *sw-reset* (if (logtest state +pad-start+) 0 1))
  nil)

;;; ---- port A's pins ------------------------------------------------------------------------------

(defun pa-drive ()
  "the port A pins a controller grounds: a joystick's closed direction switches, or the
   paddles' triggers, the pins a paddle port does not use left alone (they read 1)"
  (let ((p0 (if (= *ctrl-p0* +ctrl-paddle+)
                (logior (if (= (aref *paddle-trig* 0) 1) #x80 0)
                        (if (= (aref *paddle-trig* 1) 1) #x40 0))
                (let ((j (aref *joy-port* 0)))
                  (logior (if (logtest j +joy-up+) #x10 0)
                          (if (logtest j +joy-down+) #x20 0)
                          (if (logtest j +joy-left+) #x40 0)
                          (if (logtest j +joy-right+) #x80 0)))))
        (p1 (if (= *ctrl-p1* +ctrl-paddle+)
                (logior (if (= (aref *paddle-trig* 2) 1) #x08 0)
                        (if (= (aref *paddle-trig* 3) 1) #x04 0))
                (let ((j (aref *joy-port* 1)))
                  (logior (if (logtest j +joy-up+) #x01 0)
                          (if (logtest j +joy-down+) #x02 0)
                          (if (logtest j +joy-left+) #x04 0)
                          (if (logtest j +joy-right+) #x08 0))))))
    (declare (type u8 p0 p1))
    (logior p0 p1)))

(defun pa-bit (bit)
  "port A's pin BIT as the chip sees it, and as its edge detector watches it: an input pin's
   wire (a pull-up holds it 1, a closed switch grounds it), or an output pin's data bit, which
   a closed switch also holds low, for the port sources only a fraction of a milliamp
   [MCS6532; VCSFACTS riot.md, pa7-edge]. The 6507 makes its own PA7 edges this way, by making
   the pin an output (the suite's riot/pa7-edge)"
  (declare (type u8 bit))
  (let ((mask (ash 1 bit)))
    (declare (type u32 mask))
    (if (logtest *ddra* mask)
        (if (and (logtest *ora* mask) (not (logtest (pa-drive) mask))) 1 0)
        (if (logtest (pa-drive) mask) 0 1))))

;;; ---- the chip's registers and the timer ----------------------------------------------------------

(declaim (type u8 *ora* *ddra* *orb* *ddrb* *tim-count* *tim-flag* *tim-free*
               *tim-enable* *pa7-flag* *pa7-edge* *pa7-enable* *riot-irq* *pa7-last*)
         (type u16 *tim-div*)                          ; its divider in cycles: 1, 8, 64 or 1024
         (type u64 *tim-next* *tim-set*)
         (type (simple-array (unsigned-byte 8) (128)) *riot-ram*))
(defparameter *ora* 0)
(defparameter *ddra* 0)
(defparameter *orb* 0)
(defparameter *ddrb* 0)
(defparameter *tim-count* 0)          ; the count INTIM reads
(defparameter *tim-div* 1024)         ; its divider, in cycles
(defparameter *tim-flag* 0)           ; TIMINT bit 7
(defparameter *tim-free* 1)           ; 1: the count falls once a cycle (after zero, or at power on)
(defparameter *tim-next* 0)           ; the cycle the count next drops at
(defparameter *tim-set* 0)            ; the cycle the flag last set at (a read on it leaves the flag)
(defparameter *tim-enable* 0)         ; gates the IRQ pin only, which the console leaves unconnected
(defparameter *pa7-flag* 0)           ; TIMINT bit 6
(defparameter *pa7-edge* 0)           ; the armed polarity: 0 high to low, 1 low to high
(defparameter *pa7-enable* 0)
(defparameter *riot-irq* 0)           ; the pin's state, for the chip's own tests: it goes nowhere
(defparameter *pa7-last* 1)           ; the PA7 pin at the last access

(defparameter *riot-ram* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))

(defun riot-power-on ()
  "the chip at the console's power on: RES clears the four I/O registers and the two interrupt
   enables and arms the negative PA7 edge [MCS6532]. The RAM, the count, the flags and the
   timer's divider no data sheet gives are choices: zeroed here, and the count falls once a
   cycle from power on, as it does after its underflow, for the chip's RC releases before the
   CPU's does and it counts phase two meanwhile (VCSFACTS riot.md, open item)"
  (setq *ora* 0 *ddra* 0 *orb* 0 *ddrb* 0)
  (setq *tim-count* 0 *tim-div* 1 *tim-flag* 0 *tim-free* 1 *tim-next* 0 *tim-set* 0 *tim-enable* 0)
  (setq *pa7-flag* 0 *pa7-edge* 0 *pa7-enable* 0 *riot-irq* 0 *pa7-last* 1)
  (dotimes (i 128) (setf (aref *riot-ram* i) 0))
  nil)

(defun riot-tick ()
  "one CPU cycle: the timer's count, the PA7 edge the pins make, the IRQ the flags gate"
  (cond
    ((/= *tim-free* 0)
     (setq *tim-count* (wrap 8 (- *tim-count* 1))))
    ((>= *cycles* *tim-next*)
     (if (= *tim-count* 0)
         (setq *tim-count* #xFF *tim-flag* 1 *tim-free* 1 *tim-set* *cycles*)
         (progn (setq *tim-count* (wrap 8 (- *tim-count* 1)))
                (setq *tim-next* (wrap 64 (+ *tim-next* *tim-div*)))))))
  (let ((pin (pa-bit 7)))
    (declare (type u8 pin))
    (when (/= pin *pa7-last*)
      (when (= pin *pa7-edge*)                     ; the armed polarity: 1 to 0 with 0, 0 to 1 with 1
        (setq *pa7-flag* 1))
      (setq *pa7-last* pin)))
  (setq *riot-irq* (if (or (and (= *tim-flag* 1) (= *tim-enable* 1))
                            (and (= *pa7-flag* 1) (= *pa7-enable* 1))) 1 0))
  nil)

;;; ---- the timer's reads and writes -----------------------------------------------------------------

(defun riot-tim-read (a)
  "INTIM: the count. The flag is cleared, except on the cycle it set, where the read also
   leaves the free run as it is; a read that clears the flag ends the free run and re-arms
   the divider, so the count falls once a divider's cycles after it (MCS6532; the data
   sheet's own readings of 52 to TIM8T, VCSFACTS riot.md). A3 moves the interrupt enable"
  (declare (type u16 a))
  (setq *tim-enable* (if (logtest a #x08) 1 0))
  (unless (= *tim-set* *cycles*)               ; not the cycle the flag set on
    (setq *tim-flag* 0)
    (when (= *tim-free* 1)
      (setq *tim-free* 0 *tim-next* (wrap 64 (+ *cycles* *tim-div*)))))
  *tim-count*)

(defun riot-tim-int-read ()
  "TIMINT: bit 7 the timer's flag, bit 6 PA7's; the read clears PA7's flag only and leaves the
   timer's [MCS6532]"
  (let ((v (logior (ash *tim-flag* 7) (ash *pa7-flag* 6))))
    (declare (type u8 v))
    (setq *pa7-flag* 0)
    v))

(defun riot-tim-write (a v)
  "an interval write: the count, its divider and the flag cleared, the interrupt enable from A3"
  (declare (type u16 a) (type u8 v))
  (let ((d (logand a 3)))
    (declare (type u8 d))
    (setq *tim-count* v *tim-free* 0 *tim-flag* 0 *tim-set* 0
          *tim-div* (if (= d 0) 1 (if (= d 1) 8 (if (= d 2) 64 1024)))
          *tim-next* (wrap 64 (+ *cycles* 1))
          *tim-enable* (if (logtest a #x08) 1 0)))
  nil)

(defun riot-edge-write (a)
  "PA7's edge control: A0 the polarity, A1 the interrupt enable, the data ignored [MCS6532]"
  (declare (type u16 a))
  (setq *pa7-edge* (if (logtest a #x01) 1 0) *pa7-enable* (if (logtest a #x02) 1 0))
  nil)

;;; ---- the ports' reads and writes ------------------------------------------------------------------

(defun riot-pa-read ()
  "port A as the program reads it: every bit from its pin (PA-BIT), so a read and the edge
   detector see one value"
  (let ((v 0))
    (declare (type u8 v))
    (dotimes (k 8)
      (when (= (pa-bit k) 1) (setq v (logior v (ash 1 k)))))
    v))

(defun riot-pb-read ()
  "port B: the bits it drives from its output register, the rest from the pins"
  (wrap 8 (logior (logand *orb* *ddrb*)
                  (logand (wrap 8 (lognot *ddrb*)) (wrap 8 (lognot (pb-drive)))))))

(defun riot-ports-write (a v)
  "a port register write: ORA and ORB store all eight bits whatever the directions [MCS6532]"
  (declare (type u16 a) (type u8 v))
  (case (logand a 3)
    (0 (setq *ora* v))
    (1 (setq *ddra* v))
    (2 (setq *orb* v))
    (t (setq *ddrb* v)))
  nil)

;;; ---- the chip's decode ---------------------------------------------------------------------------

(defun riot-ram-byte (a)
  "the RAM byte at bus address A (13 bits): A0 to A6 pick it, every other line is a mirror"
  (declare (type u16 a))
  (aref *riot-ram* (logand a #x7F)))

(defun riot-ram-write (a v)
  (declare (type u16 a) (type u8 v))
  (setf (aref *riot-ram* (logand a #x7F)) v)
  nil)

(defun riot-io-read (a)
  "the I/O and timer half's read (the chip selected, RS high): the four port registers
   (A2 0), INTIM (A2 1, A0 0) or TIMINT (A2 1, A0 1)"
  (declare (type u16 a))
  (if (not (logbitp 2 a))
      (case (logand a 3)
        (0 (riot-pa-read))
        (1 *ddra*)
        (2 (riot-pb-read))
        (t *ddrb*))
      (if (not (logbitp 0 a)) (riot-tim-read a) (riot-tim-int-read))))

(defun riot-io-write (a v)
  "the I/O and timer half's write: the port registers (A2 0), PA7's edge control (A2 1, A4 0)
   or an interval (A2 1, A4 1)"
  (declare (type u16 a) (type u8 v))
  (if (not (logbitp 2 a))
      (riot-ports-write a v)
      (if (not (logbitp 4 a)) (riot-edge-write a) (riot-tim-write a v)))
  nil)

;;; ---- the peek (mem.lisp) ---------------------------------------------------------------------------

(defun riot-io-peek (a)
  "the I/O half's byte with no cycle and no effect: the timer's reads clear their flags, so
   the peek gives the registers as they stand"
  (declare (type u16 a))
  (if (not (logbitp 2 a))
      (case (logand a 3)
        (0 (riot-pa-read))
        (1 *ddra*)
        (2 (riot-pb-read))
        (t *ddrb*))
      (if (not (logbitp 0 a)) *tim-count* (logior (ash *tim-flag* 7) (ash *pa7-flag* 6)))))
