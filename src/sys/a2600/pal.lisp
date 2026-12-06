;;;; pal.lisp - the TIA's palette: a colour byte to a pixel, on NTSC and on PAL.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A colour register's bits 7 to 4 are the hue and its bits 3 to 1 the
;;;; luminance; bit 0 is not wired to the colour decode [VCSFACTS tia.md]. The
;;;; TIA puts the luminance out as a DC level and the hue as a 15-step phase of
;;;; the colour carrier [SPG TIA 1A 9, 10; Ball 2003].
;;;;
;;;; NTSC follows Ball's published conversion [VCSFACTS tia.md]: Y = L / 7 and
;;;; S = 0.3432 (the burst's amplitude, 20 of 92.5 IRE, over the 63% white the
;;;; CX2600's resistors give), with hue H from 1 to 15 at the angle
;;;; 180 degrees - (H - 1) x 360/14 degrees, so hue 15 lands back on hue 1 and
;;;; $1x and $Fx are the same colour. U = S cos theta and V = S sin theta, then
;;;; R = Y + 1.140 V, G = Y - 0.3947 U - 0.5808 V and B = Y + 2.033 U, each
;;;; clipped to 0 to 1 and times 255.
;;;;
;;;; The display's gamma step *(unverified: no sheet that we cite names the CRT's
;;;; exponent; 2.2 is the usual figure for a television's display)*: the picture's light
;;;; comes from a cathode ray tube driven by a non-linear transfer, so a signal level of x
;;;; is emitted as x to the power one over 2.2 [a choice: Ball 2003 left the gamma open,
;;;; as [VCSFACTS tia.md, section 19.4] records]. The stage is a property of the display
;;;; and not of the TIA, and it is applied after the conversion above, once each level is
;;;; clipped to its range.
;;;;
;;;; The 360/14 step is a choice: the delay that sets it is a potentiometer,
;;;; which the service manual adjusts until two bars match and a forum report
;;;; names those hues as 1 and 15 [VCSFACTS tia.md]. The design figure of 24
;;;; degrees gives 128 colours instead of 120.
;;;;
;;;; PAL: hues 0, 1, 14 and 15 are grey, and the twelve hues 2 to 13 sit at 30
;;;; degrees, the even ones on V's positive half and each odd one the mirror of
;;;; the even hue before it, the only arrangement that reproduces every
;;;; documented hue name and every hardware-confirmed colour [2K6SPECS;
;;;; VCSFACTS tia.md].
;;;;
;;;; The table is built once, at load time, in 16.16 fixed point: ctil has no
;;;; transcendentals (docs/lisp.md), and four terms of the series over a
;;;; quadrant are inside a part in a million.

(in-package :sys.a2600)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +pal-one+ 65536)          ; 1.0 in 16.16
  (defconstant +pal-2pi16+ 411775)       ; 2 pi in 16.16
  (defconstant +pal-quarter+ 102943)     ; a quarter turn in 16.16

  (defun pal-rad16 (deg)
    "an angle in DEGREES as 16.16 radians, in 0 to 2 pi"
    (declare (type fixnum deg))
    (mod (floor (* (mod deg 360) +pal-2pi16+) 360) +pal-2pi16+))

  (defun pal-sin-raw16 (x)
    "sin X for |X| at most a quarter turn: four terms of the series, in 16.16"
    (declare (type u64 x))
    (let* ((x2 (ash (* x x) -16))
           (x3 (ash (* x x2) -16))
           (x5 (ash (* x3 x2) -16))
           (x7 (ash (* x5 x2) -16)))
      (declare (type u64 x2 x3 x5 x7))
      (- (+ x (- (floor x3 6) (floor x5 120))) (floor x7 5040))))

  (defun pal-cos-raw16 (x)
    "cos X for |X| at most a quarter turn: four terms of the series, in 16.16"
    (declare (type u64 x))
    (let* ((x2 (ash (* x x) -16))
           (x4 (ash (* x2 x2) -16))
           (x6 (ash (* x4 x2) -16)))
      (declare (type u64 x2 x4 x6))
      (- (+ +pal-one+ (- (floor x2 2) (floor x4 24))) (floor x6 720))))

  (defun pal-sincos16 (a)
    "sin and cos of an angle in 16.16 radians as a cons, by the quadrant's symmetry"
    (declare (type s32 a))
    (let ((x (mod a +pal-2pi16+)))
      (declare (type u32 x))
      (cond ((< x +pal-quarter+)
             (cons (pal-sin-raw16 x) (pal-cos-raw16 x)))
            ((< x (* 2 +pal-quarter+))
             (let ((y (- x +pal-quarter+)))
               (declare (type u32 y))
               (cons (pal-cos-raw16 y) (- (pal-sin-raw16 y)))))
            ((< x (* 3 +pal-quarter+))
             (let ((y (- x (* 2 +pal-quarter+))))
               (declare (type u32 y))
               (cons (- (pal-sin-raw16 y)) (- (pal-cos-raw16 y)))))
            (t
             (let ((y (- x (* 3 +pal-quarter+))))
               (declare (type u32 y))
               (cons (- (pal-cos-raw16 y)) (pal-sin-raw16 y)))))))

  (defun pal-angle16 (h pal-p)
    "hue H's angle in 16.16 radians: NTSC 180 degrees less 360/14 a hue after the first, so hue
     15 lands on hue 1; PAL's twelve hues at 30 degrees, the even ones on V's positive half and
     each odd one the mirror of the even hue before it"
    (declare (type u8 h pal-p))
    (if pal-p
        (if (oddp h)
            (pal-rad16 (- (- 165 (* 30 (/ (- h 3) 2)))))
            (pal-rad16 (- 165 (* 30 (/ (- h 2) 2)))))
        (- (ash +pal-2pi16+ -1) (* (1- h) (floor +pal-2pi16+ 14)))))

  (defun pal-sat16 (h pal-p)
    "hue H's saturation in 16.16: the burst's amplitude, or 0 for the greys"
    (declare (type u8 h pal-p))
    (if (or (= h 0) (and pal-p (or (= h 1) (= h 14) (= h 15))))
        0
        (floor (* 3432 65536) 10000)))

  (defun pal-clip16 (n)
    "a 16.16 level clipped to 0 to 1"
    (declare (type u64 n))
    (max 0 (min +pal-one+ n)))

  (defun pal-byte16 (n)
    "a 16.16 level in 0 to 1 as a byte, rounded"
    (declare (type u64 n))
    (floor (+ (* n 255) 32768) +pal-one+))

  (defun pal-sqrt16 (x)
    "the square root of the 16.16 level X: sqrt(X) in 16.16, by the bit-by-bit method"
    (declare (type u64 x))
    (let ((n (* x 65536)) (bit 17179869184) (res 0) (sum 0))
      (declare (type u64 n bit res sum))
      (loop while (> bit n) do (setq bit (ash bit -2)))
      (loop while (> bit 0) do
        (setq sum (+ res bit))
        (if (>= n sum)
            (progn (setq n (- n sum))
                   (setq res (+ (ash res -1) bit)))
            (setq res (ash res -1)))
        (setq bit (ash bit -2)))
      res))

  (defun pal-gamma16 (n)
    "the display's gamma step on the 16.16 level N: N to the power 29/64, which is one over
     2.2 to a part in 320 (29/64 is 0.453125 against 0.454545), built from six square roots
     chained (ctil has no transcendental)"
    (declare (type u64 n))
    (let ((b (pal-sqrt16 n)) (c 0) (d 0) (e 0) (f 0) (g 0) (p 0))
      (declare (type u64 b c d e f g p))
      (setq c (pal-sqrt16 b) d (pal-sqrt16 c) e (pal-sqrt16 d)
            f (pal-sqrt16 e) g (pal-sqrt16 f))
      (setq p (ash (* c d) -16))
      (setq p (ash (* p e) -16))
      (setq p (ash (* p g) -16))
      p))

  (defun pal-byte-value (h l pal-p)
    "the pixel of the hue H and the luminance L, as #xRRGGBBAA: the colour decoded to the
     display's three levels, clipped, and each put through the display's gamma"
    (declare (type u8 h l pal-p))
    (let* ((y (floor (* +pal-one+ l) 7))
           (sat (pal-sat16 h pal-p))
           (sc (pal-sincos16 (pal-angle16 h pal-p)))
           (u (ash (* sat (cdr sc)) -16))
           (v (ash (* sat (car sc)) -16))
           (r (pal-clip16 (+ y (floor (* 1140 v) 1000))))
           (g (pal-clip16 (- y (floor (* 3947 u) 10000) (floor (* 5808 v) 10000))))
           (b (pal-clip16 (+ y (floor (* 2033 u) 1000)))))
      (declare (type u64 y sat u v r g b))
      (logior (ash (pal-byte16 (pal-gamma16 r)) 24)
              (ash (pal-byte16 (pal-gamma16 g)) 16)
              (ash (pal-byte16 (pal-gamma16 b)) 8) #xFF)))

  (defun pal-build (pal-p)
    "the 128 colour bytes' values for one region, indexed by (byte 7 1) of the byte"
    (let ((a (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0)))
      (dotimes (h 16)
        (dotimes (l 8)
          (setf (aref a (+ (ash h 3) l)) (pal-byte-value h l pal-p))))
      a))

  (defun pal-build-secam ()
    "the 128 SECAM colour entries: only the 3-bit luminance (bits 3..1) is wired, mapping to 8 fixed colours"
    (let ((a (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0))
          (c8 #(#x000000FF #x2121FFFF #xF03C79FF #xFF50FFFF
                #x7FFF00FF #x7FFFFFFF #xFFFF3FFF #xFFFFFFFF)))
      (dotimes (h 16)
        (dotimes (l 8)
          (setf (aref a (+ (ash h 3) l)) (aref c8 l))))
      a))

  (defparameter *pal-ntsc* (pal-build nil))
  (defparameter *pal-pal* (pal-build t))
  (defparameter *pal-secam* (pal-build-secam)))

(declaim (type (simple-array (unsigned-byte 32) (128)) *pal-ntsc* *pal-pal* *pal-secam*))

(defun pal-byte (c)
  "the pixel of the colour byte C, in the run's region, as #xRRGGBBAA"
  (declare (type u8 c))
  (let ((idx (logand (ash c -1) #x7F)))
    (declare (type u8 idx))
    (cond ((= *region* +pal+) (aref *pal-pal* idx))
          ((= *region* +secam+) (aref *pal-secam* idx))
          (t (aref *pal-ntsc* idx)))))
