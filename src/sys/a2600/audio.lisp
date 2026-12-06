;;;; audio.lisp - the TIA's two sound channels (AUDC, AUDF, AUDV) and 48 kHz host output.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each channel has a 5-bit frequency divider (AUDF, 0..31 -> divide by N+1),
;;;; a 4-bit polynomial counter (P4), a 5-bit polynomial counter (P5) and a
;;;; 9-bit polynomial counter (P9, used when AUDC = 8), clocked at colour-clock
;;;; / 114 (~31.4 kHz NTSC, ~31.1 kHz PAL/SECAM). The two 4-bit volume levels
;;;; (AUDV0, AUDV1, 0..15) sum to 0..30 and are resampled to 48 kHz stereo f32
;;;; blocks of 256 frames (host-audio-block, host-audio-period).

(in-package :sys.a2600)

(declaim (type u8 *audio-on* *aud-clk*)
         (type u32 *aud-out-buf* *aud-out-n*)
         (type u64 *aud-phase* *aud-periods*)
         (type (simple-array (unsigned-byte 8) (2)) *aud-c* *aud-f* *aud-v* *aud-div* *aud-out* *aud-div3*)
         (type (simple-array (unsigned-byte 16) (2)) *aud-p4* *aud-p5* *aud-p9*))

(defparameter *audio-on* 1)
(defparameter *aud-clk* 0)             ; colour-clock divider, 0..113
(defparameter *aud-out-buf* 0)         ; 256 stereo f32 frames in staging memory
(defparameter *aud-out-n* 0)
(defparameter *aud-phase* 0)           ; 48 kHz resampler accumulator
(defparameter *aud-periods* 0)

(defparameter *aud-c* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-f* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-v* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-div* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-out* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-div3* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *aud-p4* (make-array 2 :element-type '(unsigned-byte 16) :initial-element #x0F))
(defparameter *aud-p5* (make-array 2 :element-type '(unsigned-byte 16) :initial-element #x1F))
(defparameter *aud-p9* (make-array 2 :element-type '(unsigned-byte 16) :initial-element #x1FF))

(defun tia-audio-power-on ()
  "reset both TIA audio channels and the 48 kHz resampler"
  (setq *aud-clk* 0 *aud-out-n* 0 *aud-phase* 0 *aud-periods* 0)
  (dotimes (ch 2)
    (declare (type u8 ch))
    (setf (aref *aud-c* ch) 0 (aref *aud-f* ch) 0 (aref *aud-v* ch) 0
          (aref *aud-div* ch) 0 (aref *aud-out* ch) 0 (aref *aud-div3* ch) 0
          (aref *aud-p4* ch) #x0F (aref *aud-p5* ch) #x1F (aref *aud-p9* ch) #x1FF))
  nil)

(defun tia-audio-write (r v)
  "handle writes to AUDC0/1 ($15/$16), AUDF0/1 ($17/$18), AUDV0/1 ($19/$1A)"
  (declare (type u8 r v))
  (cond ((or (= r #x15) (= r #x16))
         (let ((ch (- r #x15)))
           (declare (type u8 ch))
           (setf (aref *aud-c* ch) (logand v #x0F))))
        ((or (= r #x17) (= r #x18))
         (let ((ch (- r #x17)))
           (declare (type u8 ch))
           (setf (aref *aud-f* ch) (logand v #x1F))))
        ((or (= r #x19) (= r #x1A))
         (let ((ch (- r #x19)))
           (declare (type u8 ch))
           (setf (aref *aud-v* ch) (logand v #x0F)))))
  nil)

(defun tia-audio-div3-p (ch)
  "1 every third pulse on channel CH (for AUDC modes 12..15)"
  (declare (type u8 ch))
  (let ((d3 (aref *aud-div3* ch)))
    (declare (type u8 d3))
    (if (= d3 0)
        (progn (setf (aref *aud-div3* ch) 2) 1)
        (progn (setf (aref *aud-div3* ch) (- d3 1)) 0))))

(defun tia-audio-step-ch (ch)
  "clock audio channel CH once at ~31.4 kHz"
  (declare (type u8 ch))
  (let ((d (aref *aud-div* ch)))
    (declare (type u8 d))
    (if (> d 0)
        (setf (aref *aud-div* ch) (- d 1))
        (progn
          (setf (aref *aud-div* ch) (aref *aud-f* ch))
          (let* ((c (aref *aud-c* ch))
                 (p5 (aref *aud-p5* ch))
                 (p4 (aref *aud-p4* ch))
                 (p9 (aref *aud-p9* ch))
                 (p5-next (logior (ash p5 -1) (ash (logxor (logand p5 1) (logand (ash p5 -2) 1)) 4))))
            (declare (type u8 c) (type u16 p5 p4 p9 p5-next))
            (setf (aref *aud-p5* ch) (if (= p5-next 0) #x1F p5-next))
            (when (or (< c 12) (= (tia-audio-div3-p ch) 1))
              (cond ((or (= c 0) (= c 11))
                     (setf (aref *aud-out* ch) 1))
                    ((= c 8)
                     (let ((p9-next (logior (ash p9 -1) (ash (logxor (logand p9 1) (logand (ash p9 -4) 1)) 8))))
                       (declare (type u16 p9-next))
                       (setf (aref *aud-p9* ch) (if (= p9-next 0) #x1FF p9-next)
                             (aref *aud-out* ch) (logand p9 1))))
                    ((or (= c 7) (= c 9) (= c 15))
                     (setf (aref *aud-out* ch) (logand p5 1)))
                    ((or (= c 6) (= c 10) (= c 14))
                     (when (= p5 #x01) (setf (aref *aud-out* ch) 1))
                     (when (= p5 #x10) (setf (aref *aud-out* ch) 0)))
                    ((or (= c 4) (= c 5) (= c 12) (= c 13))
                     (setf (aref *aud-out* ch) (logxor (aref *aud-out* ch) 1)))
                    ((or (= c 1)
                         (and (= c 2) (or (= p5 #x01) (= p5 #x10)))
                         (and (= c 3) (= (logand p5 1) 1)))
                     (let ((p4-next (logior (ash p4 -1) (ash (logxor (logand p4 1) (logand (ash p4 -1) 1)) 3))))
                       (declare (type u16 p4-next))
                       (setf (aref *aud-p4* ch) (if (= p4-next 0) #x0F p4-next)
                             (aref *aud-out* ch) (logand p4 1))))))))))
  nil)

(defun tia-audio-sample ()
  "current mixed TIA audio level, 0..30"
  (+ (if (= (aref *aud-out* 0) 1) (aref *aud-v* 0) 0)
     (if (= (aref *aud-out* 1) 1) (aref *aud-v* 1) 0)))

(defun tia-audio-emit (level)
  "emit one 48 kHz stereo f32 frame from mixed level 0..30"
  (declare (type u8 level))
  (when (= *aud-out-buf* 0)
    (setq *aud-out-buf* (stage-alloc 2048)))
  (let* ((s (- (/ (float level 1.0) 30.0) 0.5))
         (bits (f32-bits s))
         (ea (+ *aud-out-buf* (* 8 *aud-out-n*))))
    (declare (type u32 bits ea))
    (mem-write 32 ea bits)
    (mem-write 32 (+ ea 4) bits))
  (setq *aud-out-n* (+ *aud-out-n* 1))
  (when (>= *aud-out-n* 256)
    (host-audio-block 0 *aud-out-buf* 2 #x3F800000)
    (host-audio-period *aud-periods*)
    (setq *aud-periods* (+ *aud-periods* 1) *aud-out-n* 0))
  nil)

(defun tia-audio-tick ()
  "advance TIA audio by one colour clock (~3.58 MHz)"
  (setq *aud-clk* (+ *aud-clk* 1))
  (when (>= *aud-clk* 114)
    (setq *aud-clk* 0)
    (tia-audio-step-ch 0)
    (tia-audio-step-ch 1)
    (when (= *audio-on* 1)
      (let ((rate (if (= *region* +ntsc+) 31400 31113))
            (lvl (tia-audio-sample)))
        (declare (type u64 rate) (type u8 lvl))
        (setq *aud-phase* (+ *aud-phase* 48000))
        (loop while (>= *aud-phase* rate) do
          (setq *aud-phase* (- *aud-phase* rate))
          (tia-audio-emit lvl)))))
  nil)
