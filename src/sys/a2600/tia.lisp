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
;; ([SPG read summary; 2K6SPECS "Video Collision"])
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
         (type (simple-array (unsigned-byte 8) (4)) *inpt-charge*) (type u8 *latch0* *latch1*))
(defparameter *hclk* 0)               ; the line's colour clock, 0 to 227
(defparameter *cclk* 0)               ; the colour clocks since power on
(defparameter *vsync* 0)              ; VSYNC D1
(defparameter *wsync* 0)              ; the WSYNC latch: the CPU's RDY is low while it is set
(defparameter *rsync-in* 0)           ; colour clocks until RSYNC restarts the line
(defparameter *tia-r* (make-array 45 :element-type '(unsigned-byte 8) :initial-element 0)
  "the write registers $00 to $2C, latched as the hardware latches them")
(defparameter *collide* 0)            ; the fifteen collision latches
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

;;; ---- the picture ------------------------------------------------------------------------------------
;;; The line is drawn one colour clock at a time (tia-tick), as the hardware
;;; draws it: the playfield's cell, the five movable objects and the ball share
;;; the line, one pixel a clock from the blank's end, and the priority encoder
;;; picks one colour register for the pixel [SPG TIA 1A 8; VCSFACTS tia.md].
;;;
;;; Each object has one position: the first pixel of its main copy. A strobe
;;; (RESP0, RESP1, RESM0, RESM1, RESBL) writes it with the landing rule of
;;; tia-land, and the motion clocks (HMOVE) move it. A player or a missile's
;;; strobe on the drawn line takes its position for the next line and cuts its
;;; output at the write's clock; the ball strokes at once and can be retriggered
;;; many times in a line [VCSFACTS tia.md].

(defconstant +obj-period+ 160)      ; a position counter's period, in pixels
(defconstant +blank-end+ 68)        ; the line's horizontal blank [TIAHWNOTES]
(defconstant +blank-late+ 76)       ; and with the HMOVE comb (VCSFACTS tia.md)

;; the copies' offsets from the main copy, in pixels [VCSFACTS tia.md]
(defconstant +copy-close+ 16)
(defconstant +copy-medium+ 32)
(defconstant +copy-wide+ 64)

(declaim (type (simple-array (unsigned-byte 8) (2)) *op* *om*)
         (type u8 *obl* *grp0o* *grp1o* *enablo*)
         (type (simple-array (unsigned-byte 8) (5)) *arm* *kill* *pulse-n*)
         (type u16 *blank-end* *pulse-at*) (type u8 *comb* *comb-next* *pulse-wrap*))
(defparameter *op* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
  "per player: its main copy's first pixel")
(defparameter *om* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
  "per missile: its main copy's first pixel")
(defparameter *obl* 0)                       ; the ball's main copy's first pixel
(defparameter *grp0o* 0)                     ; player 0's old graphics register (VDEL)
(defparameter *grp1o* 0)                     ; player 1's old one
(defparameter *enablo* 0)                    ; the ball's old enable bit (VDELBL)
(defparameter *arm* (make-array 5 :element-type '(unsigned-byte 8) :initial-element 0)
  "per object (the players, the missiles, the ball): 1 while its strobe's position waits for
   the next line")
(defparameter *kill* (make-array 5 :element-type '(unsigned-byte 8) :initial-element 0)
  "per object: 1 while its output is cut off at the line, after a mid-line strobe")
(defparameter *blank-end* +blank-end+)       ; this line's blank's end
(defparameter *pulse-at* #xFFFF)             ; the colour clock of the next motion pulse
(defparameter *pulse-n* (make-array 5 :element-type '(unsigned-byte 8) :initial-element 0)
  "per object: the motion pulses its HMOVE still owes it")
(defparameter *comb* 0)                      ; 1: this line's blank ends late (the comb)
(defparameter *comb-next* 0)                 ; 1: the next line's does
(defparameter *pulse-wrap* 0)                ; 1: the next pulse's slot is on the next line

;; the picture: one pixel a row, 160 across, the region's window's rows (README.md, a choice).
;; The TIA has no frame buffer of its own; this one is ours, for the presenter.
(defconstant +win-w+ 160)
(defconstant +win-h+ 264)

(declaim (type (simple-array (unsigned-byte 32) (42240)) *pix*))
(defparameter *pix* (make-array 42240 :element-type '(unsigned-byte 32) :initial-element #xFF000000))

(defun win-first ()
  "the window's first row, counted from a frame's first line (its VSYNC's end)"
  (if (= *region* +pal+) 27 19))

(defun tia-step-left (pos)
  "an object's position one pixel left, modulo the counter's period"
  (declare (type u8 pos))
  (mod (+ pos 159) +obj-period+))

;;; ---- the registers the picture reads -----------------------------------------------------------------
;;; The colour and control registers latch in *TIA-R* with every other write register
;;; (tia-write); these read the bits the picture uses.

(defun tia-ctrlpf () (aref *tia-r* #x0A))

(defun tia-grp (p)
  "player P's graphics register as it is drawn: its own with VDEL off, its old one with it on"
  (declare (type u8 p))
  (let ((old (if (= p 0) *grp0o* *grp1o*))
        (vdel (logand (aref *tia-r* (+ #x25 p)) 1)))
    (declare (type u8 old vdel))
    (if (= vdel 0) (aref *tia-r* (+ #x1B p)) old)))

(defun tia-nusiz (p) (declare (type u8 p)) (aref *tia-r* (+ #x04 p)))

(defun tia-player-size (nu)
  "NUSIZ's low three bits as the width of one copy: 1, 4 or 2"
  (declare (type u8 nu))
  (let ((m (logand nu 7)))
    (declare (type u8 m))
    (cond ((= m 7) 4) ((= m 5) 2) (t 1))))

(defun tia-copy-mask (nu)
  "NUSIZ's low three bits as its copies: bit 0 the close copy, bit 1 the medium, bit 2 the wide;
   %101 and %111 ask for one copy of their width instead"
  (declare (type u8 nu))
  (case (logand nu 7)
    (0 0) (1 1) (2 2) (3 3) (4 4) (5 0) (6 6) (t 0)))

;;; ---- the landing rule ---------------------------------------------------------------------------------

(defun tia-land (player w)
  "an object's first pixel, a player's when PLAYER is 1 and a missile's or the ball's when it is
   0: the later of the strobe's own arm (W + 5, or W + 4) and the blanking arm (three clocks
   after the blank ends, or two) [VCSFACTS tia.md], taken modulo the counter's period"
  (declare (type u8 player) (type u16 w))
  (let* ((strobed (+ w (if (= player 1) 5 4)))
         (blanking (+ *blank-end* (if (= player 1) 3 2)))
         (first (max strobed blanking)))
    (declare (type u32 strobed blanking first))
    (logand (mod (- first *blank-end*) +obj-period+) #xFF)))

(defun tia-strobe (obj player w)
  "an object's reset strobe, written at the line's colour clock W: OBJ indexes the players (0, 1),
   the missiles (2, 3) and the ball (4). In the blank the position is live at once; on the drawn
   line a player's or a missile's waits for the next line, and every object's output is cut off
   at the write's clock [VCSFACTS tia.md]"
  (declare (type u8 obj player) (type u16 w))
  (let ((pos (tia-land player w))
        (blank (< w *blank-end*)))
    (declare (type u8 pos) (type boolean blank))
    (if (< obj 2)
        (setf (aref *op* obj) pos)
        (if (< obj 4) (setf (aref *om* (- obj 2)) pos)
            (setq *obl* pos)))
    (setf (aref *kill* obj) (if blank 0 1))
    (setf (aref *arm* obj) (if (and (not blank) (/= obj 4)) 1 0)))
  nil)

;;; ---- the playfield -------------------------------------------------------------------------------------

(defun tia-pf-bit (x)
  "the playfield's bit at pixel X: its 20 cells over the left half (PF0's high nibble reversed,
   PF1's bits from D7 down, PF2's from D0 up), and over the right the same 20 cells in the same
   order or, with CTRLPF D0 set, their mirror [SPG 5.0; VCSFACTS tia.md]"
  (declare (type u32 x))
  (let* ((right (>= x 80))
         (reflect (and right (/= (logand (tia-ctrlpf) 1) 0)))
         (cell (if (not right)
                   (ash x -2)
                   (if reflect (- 19 (ash (- x 80) -2)) (ash (- x 80) -2))))
         (b 0))
    (declare (type u32 cell) (type u8 b))
    (cond ((< cell 4) (setq b (ldb (byte 1 (+ 4 cell)) (aref *tia-r* #x0D))))
          ((< cell 12) (setq b (ldb (byte 1 (- 11 cell)) (aref *tia-r* #x0E))))
          (t (setq b (ldb (byte 1 (- cell 12)) (aref *tia-r* #x0F)))))
    b))

;;; ---- the objects ---------------------------------------------------------------------------------------

(defun tia-missile-pos (m)
  "missile M's position as it draws: its own, or the player's plus the offset RESMP locks it at
   while it is set (four pixels at single width, six at double, ten at quad [VCSFACTS tia.md])"
  (declare (type u8 m))
  (if (/= (logand (aref *tia-r* (+ #x28 m)) 2) 0)
      (let ((s (tia-player-size (tia-nusiz m))))
        (declare (type u8 s))
        (let ((off (cond ((= s 4) 10) ((= s 2) 6) (t 4))))
          (declare (type u32 off))
          (logand (+ (aref *op* m) off) #xFF)))
      (aref *om* m)))

(defun tia-player-at (start size grp reflect x)
  "T when one copy of a player, at START and of the width SIZE, puts out a pixel at X: its bits
   in order unless REFP draws them the other way"
  (declare (type u32 start size x) (type u8 grp reflect))
  (let ((span (* 8 size)))
    (declare (type u32 span))
    (if (and (>= x start) (< x (+ start span)))
        (let ((bit (if (= reflect 0) (- x start) (- span (- x start) 1))))
          (declare (type u32 bit))
          (if (= (ldb (byte 1 bit) grp) 1) 1 0))
        0)))

(defun tia-player-drawn (p x)
  "T when player P (0 or 1) puts out a pixel at X: its copies, their widths, and its register's
   bits [SPG 6.0; VCSFACTS tia.md]"
  (declare (type u8 p) (type u32 x))
  (if (and (= (aref *kill* p) 0) (= (aref *arm* p) 0))
      (let* ((nu (tia-nusiz p))
             (grp (tia-grp p))
             (size (tia-player-size nu))
             (reflect (logand (ash (aref *tia-r* (+ #x0B p)) -3) 1))
             (mask (tia-copy-mask nu))
             (pos (aref *op* p))
             (drawn 0))
        (declare (type u8 nu size reflect mask drawn) (type u32 pos))
        (when (= (tia-player-at pos size grp reflect x) 1) (setq drawn 1))
        (when (and (= 1 (logand mask 1))
                   (= (tia-player-at (logand (+ pos +copy-close+) #xFF) size grp reflect x) 1))
          (setq drawn 1))
        (when (and (= 2 (logand mask 2))
                   (= (tia-player-at (logand (+ pos +copy-medium+) #xFF) size grp reflect x) 1))
          (setq drawn 1))
        (when (and (= 4 (logand mask 4))
                   (= (tia-player-at (logand (+ pos +copy-wide+) #xFF) size grp reflect x) 1))
          (setq drawn 1))
        (if (= drawn 1) 1 0))
      0))

(defun tia-missile-drawn (m x)
  "T when missile M (0 or 1) puts out a pixel at X: its copies and its width, or nothing while
   RESMP hides it [SPG NUSIZ0; VCSFACTS tia.md]"
  (declare (type u8 m) (type u32 x))
  (if (and (= (logand (aref *tia-r* (+ #x28 m)) 2) 0)
           (= (logand (aref *tia-r* (+ #x1D m)) 2) 2)
           (= (aref *kill* (+ 2 m)) 0) (= (aref *arm* (+ 2 m)) 0))
      (let* ((nu (tia-nusiz m))
             (mask (tia-copy-mask nu))
             (w (let ((b (logand (ash nu -4) 3)))
                  (declare (type u8 b))
                  (cond ((= b 0) 1) ((= b 1) 2) ((= b 2) 4) (t 8))))
             (pos (tia-missile-pos m))
             (drawn 0))
        (declare (type u8 nu mask w drawn) (type u32 pos))
        (when (and (>= x pos) (< x (+ pos w))) (setq drawn 1))
        (when (and (= 1 (logand mask 1)) (>= x (logand (+ pos +copy-close+) #xFF))
                   (< x (logand (+ pos +copy-close+ w) #xFF)))
          (setq drawn 1))
        (when (and (= 2 (logand mask 2)) (>= x (logand (+ pos +copy-medium+) #xFF))
                   (< x (logand (+ pos +copy-medium+ w) #xFF)))
          (setq drawn 1))
        (when (and (= 4 (logand mask 4)) (>= x (logand (+ pos +copy-wide+) #xFF))
                   (< x (logand (+ pos +copy-wide+ w) #xFF)))
          (setq drawn 1))
        (if (= drawn 1) 1 0))
      0))

(defun tia-ball-drawn (x)
  "T when the ball puts out a pixel at X: its enable bit, its old one with VDELBL, its width"
  (declare (type u32 x))
  (if (and (= (aref *kill* 4) 0) (= (aref *arm* 4) 0))
      (let ((ena (if (= (logand (aref *tia-r* #x27) 1) 0)
                     (logand (ash (aref *tia-r* #x1F) -1) 1)
                     *enablo*))
            (w (let ((b (logand (ash (tia-ctrlpf) -4) 3)))
                 (declare (type u8 b))
                 (cond ((= b 0) 1) ((= b 1) 2) ((= b 2) 4) (t 8)))))
        (declare (type u8 ena w))
        (if (and (= ena 1) (>= x *obl*) (< x (+ *obl* w))) 1 0))
      0))


;;; ---- the pixel and the collisions ------------------------------------------------------------------------

(defun tia-pixel (x)
  "the colour byte of the pixel X: the blanking level during VBLANK, else the priority encoder's"
  (declare (type u32 x))
  (if (/= (logand (aref *tia-r* 1) 2) 0)
      0
      (let ((pf (tia-pf-bit x))
            (b0 (tia-player-drawn 0 x))
            (b1 (tia-player-drawn 1 x))
            (m0 (tia-missile-drawn 0 x))
            (m1 (tia-missile-drawn 1 x))
            (bl (tia-ball-drawn x)))
        (declare (type u8 pf b0 b1 m0 m1 bl))
        (if (= (logand (tia-ctrlpf) 4) 0)
            (cond ((or (= b0 1) (= m0 1)) (aref *tia-r* #x06))         ; COLUP0
                  ((or (= b1 1) (= m1 1)) (aref *tia-r* #x07))         ; COLUP1
                  ((= pf 1) (if (= (logand (tia-ctrlpf) 2) 0)          ; the score mode
                                (aref *tia-r* #x08)                    ; COLUPF
                                (if (< x 80) (aref *tia-r* #x06) (aref *tia-r* #x07))))
                  ((= bl 1) (aref *tia-r* #x08))                       ; COLUPF
                  (t (aref *tia-r* #x09)))                             ; COLUBK
            (cond ((or (= pf 1) (= bl 1)) (aref *tia-r* #x08))         ; COLUPF in front
                  ((or (= b0 1) (= m0 1)) (aref *tia-r* #x06))
                  ((or (= b1 1) (= m1 1)) (aref *tia-r* #x07))
                  (t (aref *tia-r* #x09)))))))

;; the fifteen collision pairs, in the read registers' order: the players (0, 1), the
;; missiles (2, 3), the ball (4) and the playfield (5)
(declaim (type (simple-array (unsigned-byte 8) (30)) *collide-pairs*))
(defparameter *collide-pairs* (make-array 30 :element-type '(unsigned-byte 8)
  :initial-contents '(2 1  2 0  3 0  3 1  0 5  0 4  1 5  1 4  2 5  2 4  3 5  3 4  4 5  0 1  2 3)))

(defun tia-obj-drawn (o x)
  "T when the object O puts out a pixel at X: the players 0 and 1, the missiles 2 and 3, the ball
   4 and the playfield 5"
  (declare (type u8 o) (type u32 x))
  (case o
    (0 (tia-player-drawn 0 x))
    (1 (tia-player-drawn 1 x))
    (2 (tia-missile-drawn 0 x))
    (3 (tia-missile-drawn 1 x))
    (4 (tia-ball-drawn x))
    (t (tia-pf-bit x))))

(defun tia-collide (x)
  "the collision latches the pixel X's objects set: fifteen pairs of the six objects' serial
   outputs, which only VBLANK D1 gates and the priority encoder does not touch [SPG 10.0;
   VCSFACTS tia.md]"
  (declare (type u32 x))
  (when (= (logand (aref *tia-r* 1) 2) 0)
    (dotimes (pair 15)
      (declare (type u8 pair))
      (when (and (= (tia-obj-drawn (aref *collide-pairs* (* 2 pair)) x) 1)
                 (= (tia-obj-drawn (aref *collide-pairs* (+ 1 (* 2 pair))) x) 1))
        (setq *collide* (logior *collide* (ash 1 pair))))))
  nil)

(defun tia-store (x)
  "the pixel X's colour into the frame, at the window's row"
  (declare (type u32 x))
  (let ((c (tia-pixel x)))
    (declare (type u8 c))
    (when (>= *frame-lines* (win-first))
      (let ((row (- *frame-lines* (win-first))))
        (declare (type u32 row))
        (when (< row +win-h+)
          (setf (aref *pix* (+ (* row +win-w+) x)) (pal-byte c)))))
  nil))


(defun tia-clock-pixel ()
  "this colour clock's pixel: the clock less the blank's end on the line, and in the blank the
   pixel the line's own run carries to, which is 160 to 227: an object whose scan runs off the
   line's right edge keeps its output through the blank and so collides there [VCSFACTS tia.md]"
  (if (>= *hclk* *blank-end*)
      (- *hclk* *blank-end*)
      (+ *hclk* (- +line-clocks+ *blank-end*))))

;;; ---- the motion clocks ----------------------------------------------------------------------------------

(defun tia-hmove (w)
  "HMOVE strobed at the line's colour clock W: each object's motion register gives it its pulses,
   one on every grid slot (the line's clocks 1, 5, 9, ...) from the first slot at or after W + 7,
   and a slot in a blank moves its object one pixel left [VCSFACTS tia.md]. An HMOVE strobed on
   the line's first 20 cycles extends that line's blank (the comb), and one on its last two
   extends the next line's"
  (declare (type u16 w))
  (dotimes (i 5)
    (declare (type u8 i))
    (let* ((reg (aref *tia-r* (+ #x20 i)))
           (h (logand (ash reg -4) #x0F))
           (v (logand (logxor h 8) #x0F)))
      (declare (type u8 reg h v))
      (setf (aref *pulse-n* i) v)))
  (cond ((<= w 60) (setq *comb* 1))
        ((>= w 225) (setq *comb-next* 1)))
  (let ((slot (+ w 7)))
    (declare (type u32 slot))
    (setq slot (+ slot (mod (- 4 (mod slot 4)) 4)))
    (setq *pulse-at* (logand slot #xFFFF)))
  nil)

(defun tia-pulse-slots ()
  "the motion pulses due on this colour clock: one on every grid slot (the line's clocks 1, 5, 9,
   ...), each moving its object one pixel left in a blank"
  (when (and (/= *pulse-at* #xFFFF) (= *pulse-at* *hclk*) (= *pulse-wrap* 0))
    (let ((any 0))
      (declare (type u8 any))
      (dotimes (i 5)
        (declare (type u8 i))
        (when (/= (aref *pulse-n* i) 0)
          (setq any 1)
          (when (< *hclk* *blank-end*)
            (cond ((= i 0) (setf (aref *op* 0) (tia-step-left (aref *op* 0))))
                  ((= i 1) (setf (aref *op* 1) (tia-step-left (aref *op* 1))))
                  ((= i 4) (setq *obl* (tia-step-left *obl*)))
                  (t (setf (aref *om* (- i 2)) (tia-step-left (aref *om* (- i 2))))))))
        (setf (aref *pulse-n* i) (if (= (aref *pulse-n* i) 0) 0 (- (aref *pulse-n* i) 1))))
      (if (= any 1)
          (let ((next (+ *pulse-at* 4)))
            (declare (type u32 next))
            (if (>= next 228)
                (setq *pulse-at* (- next 228) *pulse-wrap* 1)
                (setq *pulse-at* next)))
          (setq *pulse-at* #xFFFF))))
  nil)

;;; ---- the line's clock -----------------------------------------------------------------------------

(defun tia-line-start ()
  "a line starts: the counter at 0, a line counted for the frame's guard, the objects' positions
   that a strobe on the drawn line held for now, the blank's end (68 clocks, or 76 with the
   comb), and a pulse slot held for this line"
  (setq *hclk* 0)
  (dotimes (i 5)
    (declare (type u8 i))
    (setf (aref *arm* i) 0 (aref *kill* i) 0))
  (setq *comb* *comb-next* *comb-next* 0)
  (setq *blank-end* (if (= *comb* 1) +blank-late+ +blank-end+))
  (setq *pulse-wrap* 0)
  (a2600-line)
  nil)

(defun tia-tick ()
  "one colour clock: the line's counter, its wrap or RSYNC's restart, the motion pulses due,
   and the pixel it draws [TIAHWNOTES; VCSFACTS tia.md]"
  (setq *cclk* (wrap 64 (+ *cclk* 1)))
  (if (/= *rsync-in* 0)
      (progn (setq *rsync-in* (wrap 8 (- *rsync-in* 1)))
             (when (= *rsync-in* 0) (tia-line-start)))
      (progn (setq *hclk* (wrap 16 (+ *hclk* 1)))
             (when (= *hclk* +line-clocks+) (tia-line-start))))
  (tia-pulse-slots)
  (let ((x (tia-clock-pixel)))
    (declare (type u32 x))
    (when (and (>= *hclk* *blank-end*) (< *hclk* +line-clocks+))
      (tia-store x))
    (tia-collide x))
  nil)

;;; ---- the input ports ------------------------------------------------------------------------------

;; an INPT0 to INPT3 read: the port is grounded while VBLANK D7 dumps it, and charges
;; through the paddle's pot when it does not; it reads 1 once the charge passes the input
;; threshold (SPG TIA 1A 8.B; SPG 12.1). The paddles' pot is 1 M-ohm and the port has a 68 nF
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
              ;; the objects' strobes: the position lands, and a player's or a missile's on the
              ;; drawn line waits for the next line (tia-strobe)
              ((= r #x10) (tia-strobe 0 1 *hclk*))
              ((= r #x11) (tia-strobe 1 1 *hclk*))
              ((= r #x12) (tia-strobe 2 0 *hclk*))
              ((= r #x13) (tia-strobe 3 0 *hclk*))
              ((= r #x14) (tia-strobe 4 0 *hclk*))
              ;; the delayed copies: a GRP0 write keeps player 1's graphics for its VDEL, a
              ;; GRP1 write keeps player 0's and the ball's (tia-grp, tia-ball-drawn)
              ((= r #x1B) (setq *grp1o* (aref *tia-r* #x1C)))
              ((= r #x1C) (setq *grp0o* (aref *tia-r* #x1B)
                               *enablo* (logand (ash (aref *tia-r* #x1F) -1) 1)))
              ((= r #x2A) (tia-hmove *hclk*))
              ((= r #x2B) (dotimes (i 5)
                            (declare (type u8 i))
                            (setf (aref *tia-r* (+ #x20 i)) 0)))
              (t nil)))))
  nil)

;;; ---- power on ---------------------------------------------------------------------------------------

(defun tia-power-on ()
  "the chip at the console's power on: no source gives the registers' or the counter's
   power-on values; they are zeroed here, the line starts at its colour clock 0, the input
   latches start disabled and at true, and the dumped ports' capacitors start discharged
   (choices, README.md)"
  (setq *hclk* 0 *cclk* 0 *vsync* 0 *wsync* 0 *rsync-in* 0 *collide* 0 *latch0* 1 *latch1* 1)
  (setq *blank-end* +blank-end+ *pulse-at* #xFFFF *pulse-wrap* 0 *comb* 0 *comb-next* 0)
  (setq *grp0o* 0 *grp1o* 0 *enablo* 0 *obl* 0)
  (dotimes (i 45) (setf (aref *tia-r* i) 0))
  (dotimes (i 2) (setf (aref *op* i) 0 (aref *om* i) 0))
  (dotimes (i 5) (setf (aref *arm* i) 0 (aref *kill* i) 0 (aref *pulse-n* i) 0))
  (dotimes (i 4) (setf (aref *inpt-charge* i) 0))
  (dotimes (i (* +win-w+ +win-h+)) (setf (aref *pix* i) #xFF000000))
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