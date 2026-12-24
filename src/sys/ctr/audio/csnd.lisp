;;;; csnd.lisp - the CSND sound hardware: 32 channels of PCM8, PCM16 and IMA-ADPCM from physical memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; After ScarletNX's src/3ds/audio/csnd.c and csnd.h ([SCARLETNX]), ported
;;;; from Azahar's audio_core/csnd.cpp at 6e42de8 (Copyright 2014-2026 Citra
;;;; Emulator Project / Azahar Emulator Project, GPL-2.0-or-later)
;;;; (unverified): each channel plays at its timer's rate (#x10000 - timer
;;;; in 1/2048 of a 32728 Hz sample, at least #x42), one-shot or looping,
;;;; held or not, with linear interpolation or none, at its own volume
;;;; (#x8000 unity), mixed at the master volume (unity: csnd:SND never sets
;;;; it) into stereo. PSG and noise play silence, as in Azahar; the capture
;;;; units keep their registers and capture nothing.
;;;;
;;;; A channel's control (CNT): 6 interpolate, 7 hold, 10-11 the loop (0
;;;; manual, 1 normal, 2 one-shot, 3 normal without reload), 12-13 the format
;;;; (0 PCM8, 1 PCM16, 2 IMA-ADPCM, 3 PSG), 14 run, 15 enable.

(in-package :sys.ctr.hle)

(defconstant +csnd-channels+ 32)
(defconstant +csnd-interpolate+ #x40)
(defconstant +csnd-hold+ #x80)
(defconstant +csnd-run+ #x4000)
(defconstant +csnd-enable+ #x8000)
(defconstant +csnd-loop-reload+ #x80000000)

(defmacro define-csnd-table (type n &rest names)
  `(progn (declaim (type (simple-array ,type (,n)) ,@names))
          ,@(mapcar (lambda (x) `(defparameter ,x (make-array ,n :element-type ',type :initial-element 0))) names)))
(define-csnd-table u16 32 *ch-cnt* *ch-timer* *ch-vol-l* *ch-vol-r* *ch-cvol-l* *ch-cvol-r*)
;; the registers, then the block playing: its address, the size latched for it, the byte reached and
;; the timer's count in 1/2048 output samples
(define-csnd-table u32 32 *ch-start* *ch-size* *ch-loop* *ch-adpcm* *ch-loop-adpcm* *ch-block* *ch-block-size*
                   *ch-position* *ch-counter*)
(define-csnd-table s16 32 *ch-previous* *ch-current* *ch-predictor*)
(define-csnd-table u8 32 *ch-index* *ch-high* *ch-holding*)
(define-csnd-table u16 2 *cap-cnt* *cap-timer*)
(define-csnd-table u32 2 *cap-address* *cap-size*)
(declaim (type u32 *csnd-channel-mask* *csnd-capture-mask*))
(defparameter *csnd-channel-mask* 0)
(defparameter *csnd-capture-mask* 0)

(defun csnd-hw-reset ()
  (dotimes (c +csnd-channels+)
    (setf (aref *ch-cnt* c) 0 (aref *ch-timer* c) 0 (aref *ch-vol-l* c) 0 (aref *ch-vol-r* c) 0
          (aref *ch-cvol-l* c) 0 (aref *ch-cvol-r* c) 0 (aref *ch-start* c) 0 (aref *ch-size* c) 0
          (aref *ch-loop* c) 0 (aref *ch-adpcm* c) 0 (aref *ch-loop-adpcm* c) 0 (aref *ch-block* c) 0
          (aref *ch-block-size* c) 0 (aref *ch-position* c) 0 (aref *ch-counter* c) 0 (aref *ch-previous* c) 0
          (aref *ch-current* c) 0 (aref *ch-predictor* c) 0 (aref *ch-index* c) 0 (aref *ch-high* c) 0
          (aref *ch-holding* c) 0))
  (dotimes (u 2) (setf (aref *cap-cnt* u) 0 (aref *cap-timer* u) 0 (aref *cap-address* u) 0 (aref *cap-size* u) 0))
  (setq *csnd-channel-mask* 0 *csnd-capture-mask* 0)
  nil)

(defun ch-format (c) (declare (type u32 c)) (logand (ash (aref *ch-cnt* c) -12) 3))
(defun ch-loop-mode (c) (declare (type u32 c)) (logand (ash (aref *ch-cnt* c) -10) 3))
(defun ima-index-of (state) (declare (type u32 state)) (min (adpcm-last ima) (logand (ash state -16) #x7F)))
(defun ch-period (c) (declare (type u32 c)) (max #x42 (- #x10000 (aref *ch-timer* c))))

(defun ch-start (c)
  (declare (type u32 c))
  (setf (aref *ch-block* c) (aref *ch-start* c) (aref *ch-block-size* c) (aref *ch-size* c)
        (aref *ch-position* c) 0 (aref *ch-counter* c) 0 (aref *ch-high* c) 0 (aref *ch-holding* c) 0
        (aref *ch-previous* c) 0 (aref *ch-current* c) 0
        (aref *ch-predictor* c) (sext 16 (logand (aref *ch-adpcm* c) #xFFFF))
        (aref *ch-index* c) (ima-index-of (aref *ch-adpcm* c)))
  nil)

(defun ch-stop (c)
  (declare (type u32 c))
  (setf (aref *ch-adpcm* c) (logior (wrap 16 (aref *ch-predictor* c)) (ash (aref *ch-index* c) 16))
        (aref *ch-cnt* c) (logand (aref *ch-cnt* c) (lognot +csnd-enable+) #xFFFF))
  nil)

(defun csnd-set-cnt (c cnt)
  "CNT: enabled starts the block from its start and ADPCM state, disabled stops (the state kept), HOLD
   cleared lets a held sample go"
  (declare (type u32 c cnt))
  (let ((was (logand (aref *ch-cnt* c) +csnd-enable+)))
    (declare (type u32 was))
    (setf (aref *ch-cnt* c) (logand cnt #xFFFF))
    (cond ((and (= was 0) (/= (logand cnt +csnd-enable+) 0)) (ch-start c))
          ((and (/= was 0) (= (logand cnt +csnd-enable+) 0)) (ch-stop c) (setf (aref *ch-holding* c) 0)))
    (when (= (logand cnt +csnd-hold+) 0) (setf (aref *ch-holding* c) 0)))
  nil)

(defun csnd-set-volume (c l r)
  (declare (type u32 c l r))
  (setf (aref *ch-vol-l* c) (min l #x8000) (aref *ch-vol-r* c) (min r #x8000))
  nil)

(defun csnd-set-capture-volume (c l r)
  (declare (type u32 c l r))
  (setf (aref *ch-cvol-l* c) (min (logand l #xFFFF) #x8000) (aref *ch-cvol-r* c) (min (logand r #xFFFF) #x8000))
  nil)

(defun csnd-adpcm-state (c)
  "the ADPCM state: the predictor in bits 0-15, the step index in 16-22; the decoder's own while it plays"
  (declare (type u32 c))
  (if (/= (logand (aref *ch-cnt* c) +csnd-enable+) 0)
      (logior (wrap 16 (aref *ch-predictor* c)) (ash (aref *ch-index* c) 16))
      (aref *ch-adpcm* c)))

(defun csnd-busy ()
  (let ((b 0))
    (declare (type u32 b))
    (dotimes (c +csnd-channels+) (unless (= (logand (aref *ch-cnt* c) +csnd-enable+) 0) (setq b 1)))
    b))

(defun phys-byte (pa)
  "a byte of physical memory -> it, or #x100 where nothing is (Azahar's null pointer)"
  (declare (type u32 pa))
  (let ((va (ctr-paddr->vaddr pa)))
    (declare (type u32 va))
    (if (= va 0) #x100 (rd8 va))))

(defun ch-fetch (c)
  "channel C's next sample"
  (declare (type u32 c))
  (let ((a (+ (aref *ch-block* c) (aref *ch-position* c))))
    (declare (type u32 a))
    (case (ch-format c)
      (0 (let ((b (phys-byte a)))
           (setf (aref *ch-position* c) (+ (aref *ch-position* c) 1))
           (if (= b #x100) 0 (* (sext 8 b) 256))))
      (1 (let ((lo (phys-byte a)) (hi (phys-byte (+ a 1))))
           (setf (aref *ch-position* c) (+ (aref *ch-position* c) 2))
           (if (= lo #x100) 0 (sext 16 (logior lo (ash (logand hi #xFF) 8))))))
      (2 (let ((b (phys-byte a)) (high (aref *ch-high* c)))    ; two samples a byte, the low half first
           (declare (type u32 b high))
           (when (= high 1) (setf (aref *ch-position* c) (+ (aref *ch-position* c) 1)))
           (setf (aref *ch-high* c) (- 1 high))
           (adpcm-decode ima (if (= high 1) (ash b -4) b) (aref *ch-predictor* c) (aref *ch-index* c))))
      (t 0))))                                                 ; PSG and noise

(defun ch-out (c)
  (declare (type u32 c))
  (if (= (logand (aref *ch-cnt* c) +csnd-interpolate+) 0)
      (aref *ch-current* c)
      (let ((d (- (aref *ch-current* c) (aref *ch-previous* c))))
        (declare (type s64 d))
        (sext 16 (wrap 16 (+ (aref *ch-previous* c) (truncate (* d (aref *ch-counter* c)) (ch-period c))))))))

(defun ch-enabled (c)
  (declare (type u32 c))
  (/= (logand (aref *ch-cnt* c) +csnd-enable+) 0))

;; one output sample: the timer's period in 1/2048 of it; a stopped channel that holds keeps its last sample
(defvoice csnd-voice (c 32)
  (:while (or (ch-enabled c) (= (aref *ch-holding* c) 1)) :silent)
  (:branch (:while (and (ch-enabled c) (/= (logand (aref *ch-cnt* c) +csnd-run+) 0)))
           (:every (ch-period c) :by 2048 (aref *ch-counter* c) :while (ch-enabled c))
           (:branch (:while (and (/= (ch-format c) 3) (/= (ch-loop-mode c) 0)          ; the block's end
                                 (>= (aref *ch-position* c) (aref *ch-block-size* c))))
                    (:branch (:while (= (ch-loop-mode c) 2))                            ; one-shot
                             (:do (ch-stop c))
                             (:set (aref *ch-holding* c) (if (= (logand (aref *ch-cnt* c) +csnd-hold+) 0) 0 1)))
                    (:branch (:while (/= (ch-loop-mode c) 2))
                             (:set (aref *ch-block* c) (aref *ch-loop* c))
                             (:set (aref *ch-position* c) 0)
                             (:set (aref *ch-high* c) 0)
                             (:branch (:while (= (ch-loop-mode c) 1)) (:set (aref *ch-block-size* c) (aref *ch-size* c)))
                             (:branch (:while (/= (logand (aref *ch-loop-adpcm* c) +csnd-loop-reload+) 0))
                                      (:set (aref *ch-predictor* c) (sext 16 (logand (aref *ch-loop-adpcm* c) #xFFFF)))
                                      (:set (aref *ch-index* c) (ima-index-of (aref *ch-loop-adpcm* c))))
                             (:branch (:while (= (aref *ch-block-size* c) 0)) (:do (ch-stop c)))))
           (:while (ch-enabled c))
           (:set (aref *ch-previous* c) (aref *ch-current* c))
           (:sample (aref *ch-current* c) (setf (aref *ch-current* c) (ch-fetch c))))
  ;; (= holding 1): a stop inside this clock may leave the channel neither enabled nor held
  (:wave (if (ch-enabled c) (ch-out c) (if (= (aref *ch-holding* c) 1) (aref *ch-current* c) 0))
         (aref *ch-vol-l* c) (aref *ch-vol-r* c) :shift -15))

(defun csnd-render (frame at count)
  "COUNT stereo samples of the mix into FRAME (160 x 2) from sample AT"
  (declare (type (simple-array s16 (320)) frame) (type u32 at count))
  (dotimes (s count)
    (let ((l 0) (r 0))
      (declare (type s32 l r))
      (voices-sound (csnd-voice) l r)
      (setf (aref frame (* 2 (+ at s))) (clamp16 l) (aref frame (+ (* 2 (+ at s)) 1)) (clamp16 r))))
  nil)
