;;;; source.lisp - the DSP's 24 sources: buffer queues, PCM8, PCM16 and GC-ADPCM, resampling, filters, gains.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; After ScarletNX's src/3ds/audio/source.c and internal.h ([SCARLETNX]),
;;;; ported from Azahar audio_core/hle/{source,filter}.cpp and
;;;; audio_core/{codec,interpolate}.cpp at a4b335e (Copyright 2016-2026 Citra
;;;; Emulator Project / Azahar Emulator Project, GPL-2.0-or-later)
;;;; (unverified).
;;;;
;;;; A source plays the buffers the application queues in the DSP's shared
;;;; memory (dsp.lisp), the lowest buffer ID first, from FCRAM (physical
;;;; addresses, seen through CTR-PADDR->VADDR). Where Azahar decodes a whole
;;;; buffer when it starts, a source here decodes as it plays, into a ring of
;;;; 4096 stereo samples, the ADPCM decoder's state carried from sample to
;;;; sample: the samples come out the same, as the samples consumed are always
;;;; decoded and never more than a frame ahead of them. A rate above 24 is
;;;; played at 24 (a frame then takes 3840 samples of the ring; Azahar has no
;;;; bound). A looping PCM16 buffer is read again from RAM each frame from the
;;;; sample reached, as in ScarletNX: the application may rewrite it while it
;;;; plays.
;;;;
;;;; Every table has two banks of the 24 sources: 0 the source's state, 1 what
;;;; the DSP's sleep keeps of it (DSP-SOURCES-SLEEP and -WAKEUP).

(in-package :sys.ctr.hle)

(defconstant +dsp-sources+ 24)
(defconstant +dsp-samples+ 160)
(defconstant +dsp-ring+ 4096)
(defconstant +dsp-queue+ 32)
(defconstant +dsp-pcm8+ 0)
(defconstant +dsp-pcm16+ 1)
(defconstant +dsp-adpcm+ 2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *dsp-banked* nil "((table bank-size) ...): the tables DSP-SOURCES-SLEEP copies"))

(defmacro define-source-table (type per &rest names)
  "tables of TYPE, PER entries a source, for two banks of the 24 sources"
  (dolist (n names) (push (list n (* 24 per)) *dsp-banked*))
  `(progn
     (declaim (type (simple-array ,type (,(* 48 per))) ,@names))
     ,@(mapcar (lambda (n)
                 `(defparameter ,n (make-array ,(* 48 per) :element-type ',type
                                               :initial-element ,(if (eq type 'single-float) 0.0 0))))
               names)))

;; the state: enabled, mono (1) or stereo (2), format, the current buffer's of both, whether it loops,
;; whether the status says a new buffer, the interpolation (0 polyphase, 1 linear, 2 none), the filters on
(define-source-table u8 1 *s-enabled* *s-mono* *s-format* *s-cur-mono* *s-cur-format* *s-cur-loop* *s-update*
                     *s-interp* *s-simple-on* *s-biquad-on* *s-queued*)
(define-source-table u8 3 *s-ramp*)
(define-source-table u16 1 *s-sync* *s-last-id* *s-cur-id*)
;; the current buffer: its physical address and length as queued, where it is seen, its samples (the
;; length, made even for ADPCM), the sample reached (consumed), the samples decoded, the sample number
(define-source-table u32 1 *s-cur-addr* *s-cur-len* *s-cur-va* *s-size* *s-pos* *s-dec* *s-sample-no*)
(define-source-table s16 16 *s-coeffs*)
(define-source-table s16 1 *s-yn1* *s-yn2*)
(define-source-table s16 4 *s-hist*)                   ; the interpolation's xn2 (L R), then xn1 (L R)
(define-source-table u64 1 *s-fpos*)
(define-source-table single-float 12 *s-gain* *s-gain-start*)
(define-source-table single-float 1 *s-rate*)
(define-source-table s32 1 *s-simple-a1* *s-simple-b0* *s-a1* *s-a2* *s-b0* *s-b1* *s-b2*)
(define-source-table s16 2 *s-simple-y1* *s-x1* *s-x2* *s-y1* *s-y2*)
(define-source-table s16 8192 *s-ring*)                ; +dsp-ring+ stereo samples
;; the queue, +dsp-queue+ a source: the address, the length, the play position, the ADPCM history,
;; the ID, the flags (0 ADPCM history given, 1 looping, 2 from the queue (not embedded), 3 played)
(define-source-table u32 32 *q-addr* *q-len* *q-pos*)
(define-source-table u16 32 *q-yn1* *q-yn2* *q-id*)
(define-source-table u8 32 *q-flags* *q-mono* *q-format*)

(defmacro define-source-copy ()
  `(defun source-bank-copy (from to i)
     "every table's source I from bank FROM to bank TO"
     (declare (type u32 from to i))
     ,@(mapcar (lambda (e)
                 (let ((per (floor (second e) 24)))
                   `(dotimes (k ,per)
                      (setf (aref ,(first e) (+ (* to ,(second e)) (* i ,per) k))
                            (aref ,(first e) (+ (* from ,(second e)) (* i ,per) k))))))
               *dsp-banked*)
     nil))
(define-source-copy)

;; the source's own frame, made at each tick and mixed at once
(declaim (type (simple-array s16 (320)) *s-frame*))
(defparameter *s-frame* (make-array 320 :element-type 's16 :initial-element 0))

(declaim (type u32 *dsp-queue-full*))
(defparameter *dsp-queue-full* 0)

(defun clamp16 (x)
  (declare (type s64 x))
  (max -32768 (min 32767 x)))

(defun dsp32 (v)
  "a 32-bit field as the DSP, a 16-bit machine, stores it: its halves swapped"
  (declare (type u32 v))
  (logior (ash (logand v #xFFFF) 16) (ash v -16)))

;;; ---- the state at its reset ---------------------------------------------------------------------------

(defun filters-enable (i simple biquad)
  (declare (type u32 i simple biquad))
  (setf (aref *s-simple-on* i) simple (aref *s-biquad-on* i) biquad)
  (when (= simple 0)                                  ; passthrough
    (setf (aref *s-simple-y1* (* 2 i)) 0 (aref *s-simple-y1* (+ (* 2 i) 1)) 0
          (aref *s-simple-a1* i) 0 (aref *s-simple-b0* i) #x8000))
  (when (= biquad 0)
    (dotimes (c 2)
      (setf (aref *s-x1* (+ (* 2 i) c)) 0 (aref *s-x2* (+ (* 2 i) c)) 0
            (aref *s-y1* (+ (* 2 i) c)) 0 (aref *s-y2* (+ (* 2 i) c)) 0))
    (setf (aref *s-a1* i) 0 (aref *s-a2* i) 0 (aref *s-b1* i) 0 (aref *s-b2* i) 0 (aref *s-b0* i) #x4000))
  nil)

(defun source-init (i)
  "source I of bank 0 as at its reset: mono ADPCM, rate 1, nothing queued"
  (declare (type u32 i))
  (setf (aref *s-enabled* i) 0 (aref *s-mono* i) 1 (aref *s-format* i) +dsp-adpcm+ (aref *s-cur-mono* i) 1
        (aref *s-cur-format* i) +dsp-adpcm+ (aref *s-cur-loop* i) 0 (aref *s-update* i) 0 (aref *s-interp* i) 0
        (aref *s-queued* i) 0 (aref *s-sync* i) 0 (aref *s-last-id* i) 0 (aref *s-cur-id* i) 0
        (aref *s-cur-addr* i) 0 (aref *s-cur-len* i) 0 (aref *s-cur-va* i) 0 (aref *s-size* i) 0 (aref *s-pos* i) 0
        (aref *s-dec* i) 0 (aref *s-sample-no* i) 0 (aref *s-yn1* i) 0 (aref *s-yn2* i) 0 (aref *s-fpos* i) 0
        (aref *s-rate* i) 1.0)
  (dotimes (k 3) (setf (aref *s-ramp* (+ (* 3 i) k)) 0))
  (dotimes (k 16) (setf (aref *s-coeffs* (+ (* 16 i) k)) 0))
  (dotimes (k 4) (setf (aref *s-hist* (+ (* 4 i) k)) 0))
  (dotimes (k 12) (setf (aref *s-gain* (+ (* 12 i) k)) 0.0 (aref *s-gain-start* (+ (* 12 i) k)) 0.0))
  (filters-enable i 0 0)
  nil)

(defun dsp-sources-sleep ()
  (dotimes (i +dsp-sources+) (source-bank-copy 0 1 i))
  nil)

(defun dsp-sources-wakeup ()
  (dotimes (i +dsp-sources+) (source-bank-copy 1 0 i))
  nil)

;;; ---- the current buffer, decoded as it plays -------------------------------------------------------------

(defun decode-one (i k)
  "sample K of source I's current buffer into its ring"
  (declare (type u32 i k))
  (let* ((va (aref *s-cur-va* i)) (fmt (aref *s-cur-format* i)) (ch (if (= (aref *s-cur-mono* i) 2) 2 1))
         (r (* 2 (+ (* i +dsp-ring+) (logand k (- +dsp-ring+ 1))))) (l 0) (rt 0))
    (declare (type u32 va fmt ch r) (type s32 l rt))
    (cond ((>= k (aref *s-cur-len* i)) (setq l 0 rt 0))       ; ADPCM's sample past an odd length
          ((= fmt +dsp-pcm8+)
           (setq l (* (sext 8 (rd8 (+ va (* k ch)))) 256)
                 rt (if (= ch 2) (* (sext 8 (rd8 (+ va (* k 2) 1))) 256) l)))
          ((= fmt +dsp-pcm16+)
           (setq l (sext 16 (rd16 (+ va (* k ch 2))))
                 rt (if (= ch 2) (sext 16 (rd16 (+ va (* k 4) 2))) l)))
          (t
           ;; DSP-ADPCM: 8-byte frames of a header (scale 0-3, coefficient pair 4-6) and 14 nibbles, high first
           (let* ((f (+ va (* 8 (floor k 14)))) (j (mod k 14)) (header (rd8 f)) (b (rd8 (+ f 1 (ash j -1))))
                  (pair (+ (* 16 i) (* 2 (logand (ash header -4) 7)))))
             (declare (type u32 f j header b pair))
             (with-adpcm (dsp header ((aref *s-coeffs* pair) (aref *s-coeffs* (+ pair 1))))
                 ((aref *s-yn1* i) (aref *s-yn2* i))
               (setq l (adpcm-next (if (= (logand j 1) 0) (ash b -4) b)) rt l)))))
    (setf (aref *s-ring* r) l (aref *s-ring* (+ r 1)) rt))
  nil)

(defun src-sample (i k c)
  "channel C of sample K of source I's current buffer"
  (declare (type u32 i k c))
  (loop while (<= (aref *s-dec* i) k)
        do (decode-one i (aref *s-dec* i))
           (setf (aref *s-dec* i) (+ (aref *s-dec* i) 1)))
  (aref *s-ring* (+ (* 2 (+ (* i +dsp-ring+) (logand k (- +dsp-ring+ 1)))) c)))

(defun cur-left (i)
  (declare (type u32 i))
  (- (aref *s-size* i) (min (aref *s-size* i) (aref *s-pos* i))))

(defun cur-erase (i n)
  "N samples of source I's current buffer consumed (at most what is left)"
  (declare (type u32 i n))
  (setf (aref *s-pos* i) (+ (aref *s-pos* i) (min n (cur-left i))))
  ;; PCM needs no decoding to skip; ADPCM decodes through
  (when (and (/= (aref *s-cur-format* i) +dsp-adpcm+) (< (aref *s-dec* i) (aref *s-pos* i)))
    (setf (aref *s-dec* i) (aref *s-pos* i)))
  nil)

(defun cur-set (i addr len fmt mono)
  "source I's current buffer: LEN samples of FMT at physical ADDR (masked to a word, as the firmware's DMA
   reads it) -> 1, or 0 when ADDR is not memory the DSP reads"
  (declare (type u32 i addr len fmt mono))
  (let ((va (ctr-paddr->vaddr (logand addr #xFFFFFFFC))))
    (declare (type u32 va))
    (if (and (= va 0) (/= len 0))
        0
        (progn
          (setf (aref *s-cur-va* i) va (aref *s-cur-format* i) fmt (aref *s-cur-mono* i) mono
                (aref *s-cur-len* i) len (aref *s-pos* i) 0 (aref *s-dec* i) 0
                (aref *s-size* i) (if (and (= fmt +dsp-adpcm+) (logbitp 0 len)) (+ len 1) len))
          1))))

(defun cur-clear (i)
  (declare (type u32 i))
  (setf (aref *s-size* i) 0 (aref *s-pos* i) 0 (aref *s-dec* i) 0)
  nil)

;;; ---- interpolation: 24 fractional bits, two samples of history -----------------------------------------

(defun hist-or-sample (i n c)
  "the interpolation's input N (0 xn2, 1 xn1, then the current buffer from the sample reached), channel C"
  (declare (type u32 i n c))
  (if (< n 2) (aref *s-hist* (+ (* 4 i) (* 2 n) c)) (src-sample i (+ (aref *s-pos* i) (- n 2)) c)))

(defun step-over (i at linear)
  "source I's frame from sample AT on, at its rate -> the sample reached"
  (declare (type u32 i at linear))
  (let ((n (cur-left i)) (out at))
    (declare (type u32 n out))
    (unless (= n 0)
      (let* ((size (+ n 2)) (rate (min 24.0 (aref *s-rate* i))) (step (truncate (* rate 16777216.0)))
             (fpos (aref *s-fpos* i)) (inputi 0) (done 0))
        (declare (type u32 size done) (type single-float rate) (type u64 step fpos inputi))
        (loop while (and (= done 0) (< out +dsp-samples+))
              do (setq inputi (ash fpos -24))
                 (if (>= (+ inputi 2) size)
                     (setq inputi (- size 2) done 1)
                     (let ((frac (logand fpos #xFFFFFF)))
                       (declare (type s64 frac))
                       (dotimes (c 2)
                         (let ((x0 (hist-or-sample i inputi c)) (x1 (hist-or-sample i (+ inputi 1) c)))
                           (declare (type s32 x0 x1))
                           ;; a saturated difference; Azahar's unsigned product rounds down
                           (setf (aref *s-frame* (+ (* 2 out) c))
                                 (if (= linear 0)
                                     x0
                                     (sext 16 (wrap 16 (+ x0 (ash (* frac (clamp16 (- x1 x0))) -24))))))))
                       (setq out (+ out 1) fpos (+ fpos step)))))
        (let ((a0 (hist-or-sample i inputi 0)) (a1 (hist-or-sample i inputi 1))
              (b0 (hist-or-sample i (+ inputi 1) 0)) (b1 (hist-or-sample i (+ inputi 1) 1)))
          (declare (type s16 a0 a1 b0 b1))
          (setf (aref *s-hist* (* 4 i)) a0 (aref *s-hist* (+ (* 4 i) 1)) a1
                (aref *s-hist* (+ (* 4 i) 2)) b0 (aref *s-hist* (+ (* 4 i) 3)) b1))
        (setf (aref *s-fpos* i) (- fpos (* inputi 16777216)))
        ;; the two history samples and INPUTI of the buffer: the buffer's first INPUTI
        (cur-erase i inputi)))
    out))

;;; ---- filters ---------------------------------------------------------------------------------------------

(defun filters-run (i)
  (declare (type u32 i))
  (when (= (aref *s-simple-on* i) 1)
    ;; H(z) = b0 / (1 - a1 z^-1), 15 fractional bits
    (dotimes (n +dsp-samples+)
      (dotimes (c 2)
        (let ((y (clamp16 (ash (+ (* (aref *s-simple-b0* i) (aref *s-frame* (+ (* 2 n) c)))
                                  (* (aref *s-simple-a1* i) (aref *s-simple-y1* (+ (* 2 i) c))))
                               -15))))
          (declare (type s64 y))
          (setf (aref *s-frame* (+ (* 2 n) c)) y)))
      (setf (aref *s-simple-y1* (* 2 i)) (aref *s-frame* (* 2 n))
            (aref *s-simple-y1* (+ (* 2 i) 1)) (aref *s-frame* (+ (* 2 n) 1)))))
  (when (= (aref *s-biquad-on* i) 1)
    ;; H(z) = (b0 + b1 z^-1 + b2 z^-2) / (1 - a1 z^-1 - a2 z^-2), 14 fractional bits
    (dotimes (n +dsp-samples+)
      (dotimes (c 2)
        (let* ((k (+ (* 2 i) c)) (x (aref *s-frame* (+ (* 2 n) c)))
               (y (clamp16 (ash (+ (* (aref *s-b0* i) x) (* (aref *s-b1* i) (aref *s-x1* k))
                                   (* (aref *s-b2* i) (aref *s-x2* k)) (* (aref *s-a1* i) (aref *s-y1* k))
                                   (* (aref *s-a2* i) (aref *s-y2* k)))
                                -14))))
          (declare (type u32 k) (type s32 x) (type s64 y))
          (setf (aref *s-x2* k) (aref *s-x1* k) (aref *s-x1* k) x
                (aref *s-y2* k) (aref *s-y1* k) (aref *s-y1* k) y
                (aref *s-frame* (+ (* 2 n) c)) y)))))
  nil)

;;; ---- the queue -------------------------------------------------------------------------------------------

(defun queue-push (i addr len pos yn1 yn2 id flags mono fmt)
  (declare (type u32 i addr len pos yn1 yn2 id flags mono fmt))
  (let ((n (aref *s-queued* i)))
    (declare (type u32 n))
    (if (>= n +dsp-queue+)
        (progn
          (setq *dsp-queue-full* (+ *dsp-queue-full* 1))
          (when (first-time-p #x10000040)
            (say 0 "ctr: dsp: a source queues more than 32 buffers: the next ones are dropped (once)")))
        (let ((q (+ (* i +dsp-queue+) n)))
          (declare (type u32 q))
          (setf (aref *q-addr* q) addr (aref *q-len* q) len (aref *q-pos* q) pos (aref *q-yn1* q) yn1
                (aref *q-yn2* q) yn2 (aref *q-id* q) id (aref *q-flags* q) flags (aref *q-mono* q) mono
                (aref *q-format* q) fmt (aref *s-queued* i) (+ n 1)))))
  nil)

(defun dequeue (i)
  "the queued buffer with the lowest ID made source I's current -> 1, 0 when none is queued"
  (declare (type u32 i))
  (let ((n (aref *s-queued* i)) (base (* i +dsp-queue+)) (best 0))
    (declare (type u32 n base best))
    (if (= n 0)
        0
        (progn
          (dotimes (k n)
            (when (< (aref *q-id* (+ base k)) (aref *q-id* (+ base best))) (setq best k)))
          (let* ((q (+ base best)) (addr (aref *q-addr* q)) (len (aref *q-len* q)) (pos (aref *q-pos* q))
                 (yn1 (aref *q-yn1* q)) (yn2 (aref *q-yn2* q)) (id (aref *q-id* q)) (flags (aref *q-flags* q))
                 (mono (aref *q-mono* q)) (fmt (aref *q-format* q)) (last (+ base n -1)))
            (declare (type u32 q addr len pos yn1 yn2 id flags mono fmt last))
            ;; the last one into its place
            (setf (aref *q-addr* q) (aref *q-addr* last) (aref *q-len* q) (aref *q-len* last)
                  (aref *q-pos* q) (aref *q-pos* last) (aref *q-yn1* q) (aref *q-yn1* last)
                  (aref *q-yn2* q) (aref *q-yn2* last) (aref *q-id* q) (aref *q-id* last)
                  (aref *q-flags* q) (aref *q-flags* last) (aref *q-mono* q) (aref *q-mono* last)
                  (aref *q-format* q) (aref *q-format* last) (aref *s-queued* i) (- n 1))
            (when (logbitp 0 flags)
              (setf (aref *s-yn1* i) (sext 16 yn1) (aref *s-yn2* i) (sext 16 yn2)))
            (if (= (cur-set i addr len fmt mono) 0)
                (cur-clear i)                         ; not RAM: it plays as nothing
                (progn
                  ;; the first playthrough starts at the play position, a loop at the beginning
                  (setf (aref *s-sample-no* i) (if (logbitp 3 flags) 0 pos)
                        (aref *s-cur-addr* i) addr (aref *s-cur-loop* i) (logand (ash flags -1) 1)
                        (aref *s-cur-id* i) id (aref *s-last-id* i) 0
                        (aref *s-update* i) (if (and (logbitp 2 flags) (not (logbitp 3 flags))) 1 0))
                  (when (logbitp 1 flags)
                    (queue-push i addr len pos yn1 yn2 id (logior flags 8) mono fmt))
                  (cur-erase i (aref *s-sample-no* i))))
            1)))))

;;; ---- the configuration the application wrote -------------------------------------------------------------

(defun source-parse (i cfg coeffs)
  "source I's configuration at CFG (192 bytes) taken, its dirty bits cleared; COEFFS its ADPCM coefficients"
  (declare (type u32 i cfg coeffs))
  (let ((dirty (rd32 cfg)))
    (declare (type u32 dirty))
    (unless (= dirty 0)
      (when (logbitp 29 dirty) (source-init i))                               ; reset
      (when (logbitp 4 dirty) (setf (aref *s-queued* i) 0))                   ; partial reset
      (when (logbitp 16 dirty) (setf (aref *s-enabled* i) (if (= (rd8 (+ cfg #xA0)) 0) 0 1)))
      (when (logbitp 28 dirty) (setf (aref *s-sync* i) (rd16 (+ cfg #xA2))))
      (when (logbitp 18 dirty)
        (let ((r (bits-f32 (rd32 (+ cfg #x34)))))
          (declare (type single-float r))
          ;; the firmware makes garbage of these
          (setf (aref *s-rate* i) (if (> r 0.0) r 1.0))))
      (when (logbitp 2 dirty)
        (dotimes (k 16) (setf (aref *s-coeffs* (+ (* 16 i) k)) (sext 16 (rd16 (+ coeffs (* 2 k)))))))
      (dotimes (mix 3)
        (when (logbitp (+ 25 mix) dirty)
          (dotimes (c 4)
            (let ((g (+ (* 12 i) (* 4 mix) c)))
              (declare (type u32 g))
              (setf (aref *s-gain-start* g) (aref *s-gain* g)
                    (aref *s-gain* g) (bits-f32 (rd32 (+ cfg 4 (* 16 mix) (* 4 c)))))))
          (setf (aref *s-ramp* (+ (* 3 i) mix)) 1)))
      (when (logbitp 22 dirty)
        (let ((f (rd16 (+ cfg #x3A)))) (filters-enable i (logand f 1) (logand (ash f -1) 1))))
      (when (logbitp 23 dirty)
        (setf (aref *s-simple-a1* i) (sext 16 (rd16 (+ cfg #x3E))) (aref *s-simple-b0* i) (sext 16 (rd16 (+ cfg #x3C)))))
      (when (logbitp 24 dirty)
        (setf (aref *s-a2* i) (sext 16 (rd16 (+ cfg #x40))) (aref *s-a1* i) (sext 16 (rd16 (+ cfg #x42)))
              (aref *s-b2* i) (sext 16 (rd16 (+ cfg #x44))) (aref *s-b1* i) (sext 16 (rd16 (+ cfg #x46)))
              (aref *s-b0* i) (sext 16 (rd16 (+ cfg #x48)))))
      (when (logbitp 17 dirty) (setf (aref *s-interp* i) (rd8 (+ cfg #x38))))
      (let ((flags1 (rd16 (+ cfg #xB4))) (flags2 (rd16 (+ cfg #xBC))))
        (declare (type u32 flags1 flags2))
        (when (/= (logand dirty #x40000001) 0) (setf (aref *s-format* i) (logand (ash flags1 -2) 3)))
        (when (/= (logand dirty #x40000002) 0) (setf (aref *s-mono* i) (logand flags1 3)))
        (let ((play (if (logbitp 21 dirty) (dsp32 (rd32 (+ cfg #xA4))) 0)))
          (declare (type u32 play))
          (when (logbitp 3 dirty)
            ;; the embedded buffer made longer: decoded again with the new length from the address taken at
            ;; its dequeue, what has played skipped (PCM16 only, as in Azahar)
            (let ((len (dsp32 (rd32 (+ cfg #xB0)))))
              (declare (type u32 len))
              (when (and (= (aref *s-format* i) +dsp-pcm16+)
                         (= (cur-set i (aref *s-cur-addr* i) len (aref *s-format* i) (aref *s-mono* i)) 1))
                (setf (aref *s-cur-loop* i) (logand (ash flags2 -1) 1))
                ;; shorter than what has played (a game skipping dialog): the buffer starts again
                (if (< (cur-left i) (aref *s-sample-no* i))
                    (setf (aref *s-sample-no* i) 0)
                    (cur-erase i (aref *s-sample-no* i))))))
          (when (logbitp 30 dirty)
            (let ((len (dsp32 (rd32 (+ cfg #xB0)))))
              (declare (type u32 len))
              ;; an underflowed length, which one game sends, is skipped
              (unless (logbitp 31 len)
                (queue-push i (dsp32 (rd32 (+ cfg #xAC))) len play (rd16 (+ cfg #xB8)) (rd16 (+ cfg #xBA))
                            (rd16 (+ cfg #xBE)) (logand flags2 3) (aref *s-mono* i) (aref *s-format* i)))))))
      (when (logbitp 19 dirty)
        (let ((bd (rd16 (+ cfg #x4A))))
          (declare (type u32 bd))
          (dotimes (k 4)
            (when (logbitp k bd)
              (let* ((b (+ cfg #x4C (* 20 k))) (len (dsp32 (rd32 (+ b 4)))))
                (declare (type u32 b len))
                (unless (logbitp 31 len)
                  (queue-push i (dsp32 (rd32 b)) len 0 (rd16 (+ b 10)) (rd16 (+ b 12)) (rd16 (+ b 16))
                              (logior (if (= (rd8 (+ b 14)) 0) 0 1) (if (= (rd8 (+ b 15)) 0) 0 2) 4)
                              (aref *s-mono* i) (aref *s-format* i))))))
          (wr16 (+ cfg #x4A) 0)))
      (wr32 cfg 0)))
  nil)

;;; ---- a frame --------------------------------------------------------------------------------------------

(defun source-frame (i)
  "source I's frame into *S-FRAME*"
  (declare (type u32 i))
  (dotimes (k 320) (setf (aref *s-frame* k) 0))
  ;; a looping PCM16 buffer is read again from RAM, from the sample reached
  (when (and (> (cur-left i) 0) (= (aref *s-cur-loop* i) 1) (= (aref *s-cur-format* i) +dsp-pcm16+)
             (/= (aref *s-cur-addr* i) 0) (< (aref *s-sample-no* i) (aref *s-cur-len* i)))
    (setf (aref *s-dec* i) (aref *s-pos* i)))
  (if (= (cur-left i) 0)
      (when (= (dequeue i) 0)
        (setf (aref *s-enabled* i) 0 (aref *s-update* i) 1 (aref *s-last-id* i) (aref *s-cur-id* i)
              (aref *s-cur-id* i) 0))
      (let ((at 0) (tries 0))
        (declare (type u32 at tries))
        (loop while (< at +dsp-samples+)
              do (if (and (= (cur-left i) 0) (or (> tries 64) (= (progn (setq tries (+ tries 1)) (dequeue i)) 0)))
                     (setq at +dsp-samples+)
                     (let ((before (cur-left i)))
                       (declare (type u32 before))
                       ;; polyphase is not implemented in Azahar either: it plays as linear
                       (setq at (step-over i at (if (= (aref *s-interp* i) 2) 0 1)))
                       (setf (aref *s-sample-no* i) (+ (aref *s-sample-no* i) (- before (cur-left i)))))))
        (filters-run i)))
  nil)

(defun source-mix (i dest mix)
  "source I's frame into the quadraphonic mix DEST (160 x 4) with mix MIX's gains, ramped across the frame
   from the old ones after a change"
  (declare (type u32 i mix) (type (simple-array s32 (1920)) dest))
  (when (= (aref *s-enabled* i) 1)
    (let ((ramp (aref *s-ramp* (+ (* 3 i) mix))) (g0 (+ (* 12 i) (* 4 mix))))
      (declare (type u32 ramp g0))
      (dotimes (n +dsp-samples+)
        (let ((progress (* (float n 1.0) (/ 1.0 159.0))))
          (declare (type single-float progress))
          (dotimes (c 4)
            (let* ((g (aref *s-gain* (+ g0 c))) (s (aref *s-gain-start* (+ g0 c)))
                   (gain (if (= ramp 1) (+ s (* (- g s) progress)) g))
                   (x (float (aref *s-frame* (+ (* 2 n) (logand c 1))) 1.0))
                   (d (+ (* 640 mix) (* 4 n) c)))
              (declare (type single-float g s gain x) (type u32 d))
              (setf (aref dest d) (wrap-s32 (+ (aref dest d) (to32 (* gain x)))))))))))
  ;; mix done: the ramp ends
  (when (or (= (aref *s-enabled* i) 0) (= (aref *s-ramp* (+ (* 3 i) mix)) 1))
    (dotimes (c 4)
      (let ((g (+ (* 12 i) (* 4 mix) c))) (setf (aref *s-gain-start* g) (aref *s-gain* g))))
    (setf (aref *s-ramp* (+ (* 3 i) mix)) 0))
  nil)

(defun wrap-s32 (x) (declare (type s64 x)) (sext 32 (wrap 32 x)))

(defun to32 (v)
  "a float into s32, NaN 0, saturated where C would be undefined"
  (declare (type single-float v))
  (cond ((/= v v) 0) ((<= v -2147483648.0) -2147483648) ((>= v 2147483520.0) 2147483520) (t (truncate v))))
