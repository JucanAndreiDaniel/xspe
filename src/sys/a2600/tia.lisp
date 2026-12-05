;;;; tia.lisp - the TIA: the line, WSYNC, the frame's edges, the input ports and the collision reads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An MOS custom chip that makes the picture and the sound from what the
;;;; program writes to it, and this file holds what the 6507's bus cycles race
;;;; against (README.md): the horizontal counter, WSYNC (the CPU's halt), RSYNC,
;;;; VSYNC and VBLANK (the frame's edges), the six input ports and the collision
;;;; latches' reads. The playfield, the five movable objects, HMOVE and the
;;;; palette (the picture) and the two sound channels are not described yet:
;;;; their registers latch here, and README.md names them.
;;;;
;;;; The line: 228 colour clocks, one CPU cycle three of them [SPG 3.1, 3.2;
;;;; SPG TIA 1A 2.D], the pixel x at colour clock 68 + x [TIAHWNOTES]. The
;;;; counter runs 0 to 227 and restarts the line at its wrap. [TIAHWNOTES]
;;;; describes the counter as a polynomial counter that steps once every four
;;;; colour clocks; the model counts colour clocks, which gives the same counts
;;;; (the plan's way, [VCSFACTS tia.md]).
;;;;
;;;; The order in a cycle: a write is taken "when the 02 clock goes from high to
;;;; low", the end of the CPU cycle, so all three of the cycle's colour clocks
;;;; run before the access [SPG TIA 1A 1; VCSFACTS tia.md]. A write on cycle k
;;;; lands at colour clock 3k.
;;;;
;;;; WSYNC drives the CPU's RDY low until the line's next colour clock 0 [SPG
;;;; TIA 1A 2.D, SPG WSYNC]; the 6502's RDY holds only a read, never a write, so
;;;; a write cycle always completes and the CPU holds at its next read
;;;; [MCS6500 "Ready"; VCSFACTS bus.md]. The halt is mem.lisp's; the RIOT counts
;;;; through it (riot.lisp). RSYNC restarts the line three colour clocks after
;;;; the write, and releases a pending WSYNC (a choice: no source says, README.md).

(in-package :sys.a2600)

;;; ---- the line and the frame ----------------------------------------------------------------------

(defconstant +line-clocks+ 228)   ; a line, and the 68 clocks of blank before its first
                                      ; pixel: one CPU cycle is three of them (SPG 3.1, 3.2)

(defconstant +tia-regs+ #x2D)         ; the write registers $00 to $2C

;; the collision latches: the fifteen pairs, as the read registers put them
;; ([SPG read summary; 2K6SPECS "Video Collision"]; nothing sets them yet)
(defconstant +cx-m0-p1+ 0)            ; CXM0P D7
(defconstant +cx-m0-p0+ 1)            ; CXM0P D6
(defconstant +cx-m1-p0+ 2)            ; CXM1P D7
(defconstant +cx-m1-p1+ 3)            ; CXM1P D6
(defconstant +cx-p0-pf+ 4)            ; CXP0FB D7
(defconstant +cx-p0-bl+ 5)            ; CXP0FB D6
(defconstant +cx-p1-pf+ 6)            ; CXP1FB D7
(defconstant +cx-p1-bl+ 7)            ; CXP1FB D6
(defconstant +cx-m0-pf+ 8)            ; CXM0FB D7
(defconstant +cx-m0-bl+ 9)            ; CXM0FB D6
(defconstant +cx-m1-pf+ 10)           ; CXM1FB D7
(defconstant +cx-m1-bl+ 11)           ; CXM1FB D6
(defconstant +cx-bl-pf+ 12)           ; CXBLPF D7 (D6 unused)
(defconstant +cx-p0-p1+ 13)           ; CXPPMM D7
(defconstant +cx-m0-m1+ 14)           ; CXPPMM D6

(declaim (type u16 *hclk*) (type u64 *cclk*) (type u8 *vsync* *wsync* *rsync-in*)
         (type (simple-array (unsigned-byte 8) (45)) *tia-r*) (type u16 *collide*)
         (type (simple-array (unsigned-byte 64) (4)) *inpt-charge*) (type u8 *latch0* *latch1*))
(defparameter *hclk* 0)               ; the line's colour clock, 0 to 227
(defparameter *cclk* 0)               ; the colour clocks since power on
(defparameter *vsync* 0)              ; VSYNC D1
(defparameter *wsync* 0)              ; the WSYNC latch: the CPU's RDY is low while it is set
(defparameter *rsync-in* 0)           ; colour clocks until RSYNC restarts the line
(defparameter *tia-r* (make-array 45 :element-type '(unsigned-byte 8) :initial-element 0)
  "the write registers $00 to $2C, latched as the hardware latches them")
(defparameter *collide* 0)            ; the fifteen collision latches (nothing sets them yet)
(defparameter *inpt-charge* (make-array 4 :element-type '(unsigned-byte 64) :initial-element 0)
  "per dumped port: the colour clock its dump last ended at")
(defparameter *latch0* 1)             ; INPT4's latch
(defparameter *latch1* 1)             ; INPT5's latch

;;; ---- VBLANK's three bits ------------------------------------------------------------------------

(defun vblank-bit (n)
  "bit N of the VBLANK register"
  (declare (type u8 n))
  (if (logtest (aref *tia-r* 1) (ash 1 n)) 1 0))

(defun tia-pins-update ()
  "the fire latches follow the pins while the latches are enabled: a pin low clears its latch
   [SPG TIA 1A 8.C]: the program sees a press it held while it enabled the latch"
  (when (= (vblank-bit 6) 1)
    (when (= (aref *fire-pin* 0) 0) (setq *latch0* 0))
    (when (= (aref *fire-pin* 1) 0) (setq *latch1* 0)))
  nil)

;;; ---- the line's clock -----------------------------------------------------------------------------

(defun tia-line-start ()
  "a line starts: the counter at 0, a line counted for the frame's guard"
  (setq *hclk* 0)
  (a2600-line)
  nil)

(defun tia-tick ()
  "one colour clock: the counter, its wrap, or RSYNC's restart three clocks after its write"
  (setq *cclk* (wrap 64 (+ *cclk* 1)))
  (if (/= *rsync-in* 0)
      (progn (setq *rsync-in* (wrap 8 (- *rsync-in* 1)))
             (when (= *rsync-in* 0) (tia-line-start)))
      (progn (setq *hclk* (wrap 16 (+ *hclk* 1)))
             (when (= *hclk* +line-clocks+) (tia-line-start))))
  nil)

;;; ---- the input ports ------------------------------------------------------------------------------

;; an INPT0 to INPT3 read: the port is grounded while VBLANK D7 dumps it, and charges
;; through the paddle's pot when it does not; it reads 1 once the charge passes the input
;; threshold (SPG TIA 1A 8.B; SPG 12.1). The paddles' pot is 1 MΩ and the port has a 68 nF
;; capacitor, so the time to the threshold is in proportion to the pot [FSM; 2K6SPECS
;; "Controllers: Paddles"], and its full scale is the 380 scanlines 2K6SPECS measured at one
;; end of the pot, 228 colour clocks a line. With no paddle connected nothing pulls the
;; port up and it reads 0 for ever (2K6SPECS's timeout advice; the model's ports have a
;; pot always, of the place the host pad gives).
(defconstant +paddle-full-cc+ #x15310)     ; 380 lines of 228 colour clocks

(defun inpt-port (i)
  "INPT I (0 to 3) as D7: 1 when the port's charge has passed the threshold"
  (declare (type u8 i))
  (if (= (vblank-bit 7) 1)
      0
      (let ((full (* (aref *paddle-pos* i) +paddle-full-cc+))
            (out 0))
        (declare (type u32 full) (type u8 out))
        (when (>= (wrap 64 (- *cclk* (aref *inpt-charge* i))) (floor full 255))
          (setq out 1))
        out)))

(defun inpt-fire (port)
  "INPT PORT (4 the left joystick's fire, 5 the right's) as D7: the latch while VBLANK D6
   enables it, the pin otherwise [SPG TIA 1A 8.C]"
  (declare (type u8 port))
  (if (= (vblank-bit 6) 1)
      (if (= port 4) *latch0* *latch1*)
      (if (= port 4) (aref *fire-pin* 0) (aref *fire-pin* 1))))

;;; ---- the reads -------------------------------------------------------------------------------------

(defun collision-byte (r)
  "collision read register R (0 to 7) as its byte: the pair at 2R drives D7 and the one at
   2R+1 drives D6; CXBLPF (6), whose D6 is unused, drives D7 only"
  (declare (type u8 r))
  (let ((v 0))
    (declare (type u8 v))
    (when (/= (logand *collide* (ash 1 (ash r 1))) 0)
      (setq v (logior v #x80)))
    (when (and (/= r 6) (/= (logand *collide* (ash 1 (+ 1 (ash r 1)))) 0))
      (setq v (logior v #x40)))
    v))

(defun tia-read (a)
  "a TIA read: the register the low four address lines name (A4 to A6 are not decoded for a
   read), driving only its lines; the data bus keeps the last byte on the rest [VCSFACTS
   bus.md]. $0E and $0F drive nothing"
  (declare (type u16 a))
  (let ((r (logand a #x0F)) (v 0) (mask 0))
    (declare (type u8 r v) (type u16 mask))
    (cond ((< r 8) (setq v (collision-byte r) mask #xC0))
          ((< r 12) (setq v (ash (inpt-port (logand r #x03)) 7) mask #x80))
          ((< r 14) (setq v (ash (inpt-fire (+ 4 (logand r #x01))) 7) mask #x80))
          (t (setq v 0 mask 0)))
    (setq *residue* (wrap 8 (logior (logand v mask)
                                    (logand *residue* (wrap 8 (lognot mask))))))
    *residue*))

;;; ---- the writes ------------------------------------------------------------------------------------

;; the frame's edges and the input bits: VSYNC D1, VBLANK D7, D6 and D1
(defconstant +tia-vsync+ 0)
(defconstant +tia-vblank+ 1)
(defconstant +tia-wsync+ 2)
(defconstant +tia-rsync+ 3)
(defconstant +tia-cxclr+ #x2C)

(defun tia-vsync-write (v)
  "VSYNC: D1 starts vertical sync and D1 0 ends it, and the frame ends with it"
  (declare (type u8 v))
  (let ((new (if (logtest v #x02) 1 0)))
    (declare (type u8 new))
    (when (and (= *vsync* 1) (= new 0))
      (frame-end))
    (setq *vsync* new))
  nil)

(defun tia-vblank-write (v old)
  "VBLANK's edges: D6 enables the INPT4 and INPT5 latches (and disabling it resets them to
   true), and D7 grounds INPT0 to INPT3, whose charge starts when the dump ends [SPG VBLANK].
   The register itself is stored by TIA-WRITE before this; OLD is its value before it"
  (declare (type u8 v old))
  (when (and (/= (logand old #x80) 0) (= (logand v #x80) 0))
    (dotimes (i 4) (setf (aref *inpt-charge* i) *cclk*)))
  (cond ((and (= (logand old #x40) 0) (/= (logand v #x40) 0))
         (tia-pins-update))                         ; enabled: a pin low clears its latch
        ((and (/= (logand old #x40) 0) (= (logand v #x40) 0))
         (setq *latch0* 1 *latch1* 1)))             ; disabled: the latches reset to true
  (tia-pins-update)
  nil)

(defun tia-write (a v)
  "a TIA write: A0 to A5 name the register, so each appears at $xx00 and $xx40 of its window;
   a strobe acts on any write, its data ignored [SPG 2.0]"
  (declare (type u16 a) (type u8 v))
  (let ((r (logand a #x3F)))
    (declare (type u8 r))
    (when (< r +tia-regs+)
      (let ((old (aref *tia-r* r)))
        (declare (type u8 old))
        (setf (aref *tia-r* r) v)
        (cond ((= r +tia-vsync+) (tia-vsync-write v))
              ((= r +tia-vblank+) (tia-vblank-write v old))
              ((= r +tia-wsync+) (setq *wsync* 1))
              ((= r +tia-rsync+) (setq *rsync-in* 3))
              ((= r +tia-cxclr+) (setq *collide* 0))
              (t nil)))))
  nil)

;;; ---- power on ---------------------------------------------------------------------------------------

(defun tia-power-on ()
  "the chip at the console's power on: no source gives the registers' or the counter's
   power-on values; they are zeroed here, the line starts at its colour clock 0, the input
   latches start disabled and at true, and the dumped ports' capacitors start discharged
   (choices, README.md)"
  (setq *hclk* 0 *cclk* 0 *vsync* 0 *wsync* 0 *rsync-in* 0 *collide* 0 *latch0* 1 *latch1* 1)
  (dotimes (i 45) (setf (aref *tia-r* i) 0))
  (dotimes (i 4) (setf (aref *inpt-charge* i) 0))
  (read-pads)
  nil)

;;; ---- the peek (mem.lisp) ---------------------------------------------------------------------------

(defun tia-peek (a)
  "what a TIA read register drives, with no cycle and no effect: its bits on the lines it
   drives, nothing on the rest"
  (declare (type u16 a))
  (let ((r (logand a #x0F)))
    (declare (type u8 r))
    (cond ((< r 8) (logand (collision-byte r) #xC0))
          ((< r 12) (ash (inpt-port (logand r #x03)) 7))
          ((< r 14) (ash (inpt-fire (+ 4 (logand r #x01))) 7))
          (t 0))))
