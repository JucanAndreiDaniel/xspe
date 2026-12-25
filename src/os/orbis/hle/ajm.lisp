;;;; ajm.lisp - libSceAjm's instances and batches: jobs done at once, decodes giving silence.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game decodes compressed audio through the audio codec manager: it makes an instance of a codec
;;;; (sceAjmInstanceCreate) on the context (services.lisp's sceAjmInitialize: context 1), writes jobs
;;;; into a batch buffer (sceAjmBatchInitialize, sceAjmBatchJob*), starts the batch and waits for it.
;;;; There is no codec here (TODO: the codecs as data, CLAUDE.md "Do not write a codec by hand"):
;;;; every job is done when it is written, as [KYTYPS5] src/libs/ajm.cpp runs them, and its results
;;;; are in the caller's result structure when the batch is started; a wait finds it done. A decode
;;;; consumes all its input and gives silence: the whole output buffer, zeroed, in whole sample
;;;; frames, so the caller's loop (consumed, produced, samples so far) goes on as with a real stream.
;;;;
;;;; Layouts and numbers from [KYTYPS5] src/libs/ajm.cpp and src/libs/ajm/*.h:
;;;;   AjmBatchInfo (40 bytes): buffer at 0, offset at 8, size at 16, the last good job at 24 and its
;;;;     return address at 32. A job takes room in the buffer (zeroed): a control job (initialize,
;;;;     gapless) 48 bytes, a run job (decode, codec info) 64; no room: JOB_CREATION.
;;;;   AjmBatchError (32 bytes): error code s32 at 0, job address at 8, command offset u32 at 16,
;;;;     job return address at 24: zeroed, no error.
;;;;   the sideband result: result s32, internal result s32; then a decode's stream (size consumed s32,
;;;;     size produced s32, total decoded samples u64) and its frames (u32 count, u32 reserved);
;;;;     a codec info result: the result, then the codec's info: ATRAC9 (super frame size, frames in
;;;;     a super frame, next frame size, frame samples: u32 each), MP3 (header u32, crc, mode, mode
;;;;     extension, copyright, original, emphasis u8, 3 reserved u16: zero before a frame was
;;;;     decoded, and none is), M4AAC (HE-AAC: the instance's flag bit 32, reserved), Opus (frames per
;;;;     packet u32: 0 before a packet).
;;;;   AjmSidebandGaplessDecode: total samples u32, skip samples u16, skipped samples u16; a set keeps
;;;;     the total and skip and starts the current state from them on a reset or when it is empty; a
;;;;     total other than 0 and #xFFFFFFFF limits the samples decoded.
;;;;   an instance's flags: the channels in bits 0..6 (0 meaning 2), the sample encoding in 7..9
;;;;     (0 s16, 1 s32, 2 float); its handle the codec above bit 14 and a serial; the results'
;;;;     INVALID_PARAMETER bit 4; errors INVALID_CONTEXT #x80930002, INVALID_PARAMETER #x80930005,
;;;;     JOB_CREATION #x80930012.
;;;; An ATRAC9 instance's configuration (its initialize job's 4 bytes) gives its codec info: #xFE,
;;;; then MSB first a sample rate index (4 bits), a channel configuration index (3), a validation bit
;;;; (0), the frame's bytes - 1 (11), the super frame index (2: 1, 2, 4 or 8 frames); the frame's
;;;; samples 2^(6, 6, 7, 7, 7, 8, 8, 8, 6, 6, 7, 7, 7, 8, 8, 8) by the rate index. These fields are
;;;; LibAtrac9's ReadConfigData's as remembered, *unverified*: [KYTYPS5] calls that library and its
;;;; source is not in the checkout.

(in-package :os.orbis)

(defconstant +ajm-error-invalid-context+ #x80930002)
(defconstant +ajm-error-invalid-parameter+ #x80930005)
(defconstant +ajm-error-job-creation+ #x80930012)
(defconstant +ajm-result-invalid-parameter+ 4)
(defconstant +ajm-control-job-size+ 48)
(defconstant +ajm-run-job-size+ 64)
(defconstant +ajm-codec-mp3+ 0)
(defconstant +ajm-codec-at9+ 1)
(defconstant +ajm-codec-m4aac+ 2)
(defconstant +ajm-codec-opus+ 24)
(defconstant +ajm-instances+ 128)

;;; instances by slot: the handle (0: free), codec, flags, samples decoded, the gapless state (the
;;; set total and skip; the current total, skip and skipped), an ATRAC9 configuration's super frame
;;; size, frames in it and frame samples (0: none)
(declaim (type (simple-array u32 (128)) *ajm-inst* *ajm-codec* *ajm-gl-total* *ajm-gl-skip* *ajm-cur-total*
               *ajm-cur-skip* *ajm-cur-skipped* *ajm-sf-size* *ajm-sf-frames* *ajm-frame-samples*)
         (type (simple-array u64 (128)) *ajm-flags* *ajm-decoded*)
         (type u32 *ajm-serial* *ajm-batch*))
(defparameter *ajm-inst* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-codec* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-gl-total* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-gl-skip* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-cur-total* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-cur-skip* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-cur-skipped* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-sf-size* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-sf-frames* (make-array 128 :element-type 'u32 :initial-element 0))
(defparameter *ajm-frame-samples* (make-array 128 :element-type 'u32 :initial-element 0))
(declaim (type (simple-array u32 (128)) *ajm-rate*))
(defparameter *ajm-rate* (make-array 128 :element-type 'u32 :initial-element 0))   ; 0: 48 kHz
(defparameter *ajm-flags* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *ajm-decoded* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *ajm-serial* 0)
(defparameter *ajm-batch* 0)

(defun ajm-find (inst)
  "the slot of instance handle INST -> its slot, 128 when none"
  (declare (type u64 inst))
  (let ((s +ajm-instances+))
    (dotimes (i +ajm-instances+) (when (and (= s +ajm-instances+) (/= inst 0) (= (aref *ajm-inst* i) inst)) (setq s i)))
    s))

(defun ajm-zero (p n)
  "N bytes at P zeroed"
  (declare (type u64 p n))
  (dotimes (i (floor n 8)) (mem-write 64 (+ p (* 8 i)) 0 :le))
  (dotimes (i (mod n 8)) (mem-write 8 (+ p (- n 1 i)) 0))
  nil)

(defun ajm-frame-bytes (s)
  "instance S's bytes in a sample frame: its channels times its encoding's bytes"
  (declare (type u32 s))
  (let* ((f (aref *ajm-flags* s)) (ch (ldb (byte 7 0) f)) (enc (ldb (byte 3 7) f)))
    (* (if (= ch 0) 2 ch) (if (or (= enc 1) (= enc 2)) 4 2))))

(defun ajm-result (r size result)
  "a sideband of SIZE bytes at R zeroed, then its result word RESULT (nothing when R is 0)"
  (declare (type u64 r size result))
  (when (/= r 0) (ajm-zero r size) (mem-write 32 r result :le))
  nil)

(defun ajm-job (info size)
  "SIZE bytes of the batch at INFO for a job, zeroed -> 0, or JOB_CREATION when it is full"
  (declare (type u64 info size))
  (let ((buf (mem-read 64 info :le)) (off (mem-read 64 (+ info 8) :le)) (end (mem-read 64 (+ info 16) :le)))
    (if (> (+ off size) end)
        +ajm-error-job-creation+
        (progn (ajm-zero (+ buf off) size)
               (mem-write 64 (+ info 24) (+ buf off) :le)
               (mem-write 64 (+ info 32) 0 :le)
               (mem-write 64 (+ info 8) (+ off size) :le)
               0))))

(defun ajm-gapless-reset (s)
  (declare (type u32 s))
  (setf (aref *ajm-cur-total* s) (aref *ajm-gl-total* s) (aref *ajm-cur-skip* s) (aref *ajm-gl-skip* s)
        (aref *ajm-cur-skipped* s) 0)
  nil)

(defun ajm-limited-p (s)
  (declare (type u32 s))
  (let ((t0 (aref *ajm-gl-total* s))) (and (/= t0 0) (/= t0 #xFFFFFFFF))))

(defun ajm-at9-rate (i)
  "an ATRAC9 sample rate index's rate (LibAtrac9's table as remembered, *unverified*)"
  (declare (type u64 i))
  (case i (0 11025) (1 12000) (2 16000) (3 22050) (4 24000) (5 32000) (6 44100) (7 48000) (8 44100)
    (9 48000) (10 64000) (11 88200) (12 96000) (13 128000) (14 176400) (otherwise 192000)))

;; an ATRAC9 configuration (4 bytes at P) -> 1 and the instance's codec info kept, 0 when invalid
(defun ajm-at9-config (s p)
  (declare (type u32 s) (type u64 p))
  (let* ((v (logior (ash (mem-read 8 (+ p 1)) 16) (ash (mem-read 8 (+ p 2)) 8) (mem-read 8 (+ p 3))))
         (rate (ldb (byte 4 20) v)) (chcfg (ldb (byte 3 17) v)) (fbytes (+ 1 (ldb (byte 11 5) v)))
         (sf (ldb (byte 2 3) v))
         (pow (if (< (mod rate 8) 2) 6 (if (< (mod rate 8) 5) 7 8))))
    (if (or (/= (mem-read 8 p) #xFE) (logbitp 16 v) (> chcfg 5))
        0
        (progn (setf (aref *ajm-sf-size* s) (ash fbytes sf) (aref *ajm-sf-frames* s) (ash 1 sf)
                     (aref *ajm-frame-samples* s) (ash 1 pow) (aref *ajm-rate* s) (ajm-at9-rate rate))
               1))))

;;; ---- instances ------------------------------------------------------------------------------------

(defhle "libSceAjm" "sceAjmInstanceCreate" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64) (out :addr))
  (let ((s (ajm-find 0)) (c (wrap 32 codec)))
    (dotimes (i +ajm-instances+) (when (and (= s +ajm-instances+) (= (aref *ajm-inst* i) 0)) (setq s i)))
    (cond ((= out 0) +ajm-error-invalid-parameter+)
          ((/= (wrap 32 ctx) 1) +ajm-error-invalid-context+)
          ((= s +ajm-instances+) +ajm-error-invalid-parameter+)  ; *unverified*: the console's limit and code
          (t (setq *ajm-serial* (+ 1 (mod *ajm-serial* #x3FFF)))
             (let ((h (wrap 32 (logior (ash c 14) *ajm-serial*))))
               (setf (aref *ajm-inst* s) h (aref *ajm-codec* s) c (aref *ajm-flags* s) flags (aref *ajm-decoded* s) 0
                     (aref *ajm-gl-total* s) 0 (aref *ajm-gl-skip* s) 0 (aref *ajm-sf-size* s) 0
                     (aref *ajm-sf-frames* s) 0 (aref *ajm-frame-samples* s) 0 (aref *ajm-rate* s) 0)
               (ajm-gapless-reset s)
               (mem-write 32 out h :le)
               0)))))

(defhle "libSceAjm" "sceAjmInstanceDestroy" :ret :i32 :args ((ctx :u32) (inst :u32))
  (let ((s (ajm-find (wrap 32 inst))))
    (when (< s +ajm-instances+) (setf (aref *ajm-inst* s) 0))
    0))

;;; ---- batches ----------------------------------------------------------------------------------------

(defhle "libSceAjm" "sceAjmBatchInitialize" :ret :i32 :args ((buffer :addr) (size :usize) (info :addr))
  (if (or (= buffer 0) (= info 0))
      +ajm-error-invalid-parameter+
      (progn (mem-write 64 info buffer :le) (mem-write 64 (+ info 8) 0 :le) (mem-write 64 (+ info 16) size :le)
             (mem-write 64 (+ info 24) 0 :le) (mem-write 64 (+ info 32) 0 :le)
             0)))

;; (ctx info priority *error *batch): the batch's jobs are done already; its id
(defhle "libSceAjm" "sceAjmBatchStart" :ret :i32 :args ((ctx :u32) (info :addr) (priority :i32) (err :addr) (out :addr))
  (cond ((or (= info 0) (= out 0)) +ajm-error-invalid-parameter+)
        (t (when (/= err 0) (ajm-zero err 32))
           (setq *ajm-batch* (wrap 32 (+ *ajm-batch* 1)))
           (mem-write 32 out *ajm-batch* :le)
           0)))

(defhle "libSceAjm" "sceAjmBatchWait" :ret :i32 :args ((ctx :u32) (batch :u32) (timeout :u32) (err :addr))
  (when (/= err 0) (ajm-zero err 32))
  0)
(defhle "libSceAjm" "sceAjmBatchCancel" :ret :i32 :args ((ctx :u32) (batch :u32)) 0)
(defhle "libSceAjm" "sceAjmBatchErrorDump" :ret :i32 :args ((info :addr) (err :addr))
  (when (/= err 0) (ajm-zero err 32))
  0)

;;; ---- jobs --------------------------------------------------------------------------------------------

;; (info inst params params-size result): the instance (re)initialized; its gapless state from the set
;; one; an ATRAC9 instance takes its configuration
(defhle "libSceAjm" "sceAjmBatchJobInitialize" :ret :i32 :args ((info :addr) (inst :u32) (params :addr) (psize :usize) (result :addr))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (let ((s (ajm-find (wrap 32 inst))) (r 0))
        (if (= s +ajm-instances+)
            (setq r +ajm-result-invalid-parameter+)
            (progn (ajm-gapless-reset s)
                   (setf (aref *ajm-decoded* s) 0)
                   (when (= (aref *ajm-codec* s) +ajm-codec-at9+)
                     (when (or (= params 0) (< psize 4) (= (ajm-at9-config s params) 0))
                       (setq r +ajm-result-invalid-parameter+)))))
        (ajm-result result 8 r)
        (ajm-job info +ajm-control-job-size+))))

;; (info inst gapless reset result)
(defhle "libSceAjm" "sceAjmBatchJobSetGaplessDecode" :ret :i32 :args ((info :addr) (inst :u32) (gapless :addr) (reset :i32) (result :addr))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (let ((s (ajm-find (wrap 32 inst))) (r 0))
        (if (or (= s +ajm-instances+) (= gapless 0))
            (setq r +ajm-result-invalid-parameter+)
            (progn (setf (aref *ajm-gl-total* s) (mem-read 32 gapless :le)
                         (aref *ajm-gl-skip* s) (mem-read 16 (+ gapless 4) :le))
                   (when (or (/= (wrap 32 reset) 0)
                             (and (= (aref *ajm-cur-total* s) 0) (= (aref *ajm-cur-skip* s) 0)
                                  (= (aref *ajm-cur-skipped* s) 0)))
                     (ajm-gapless-reset s))))
        (ajm-result result 8 r)
        (ajm-job info +ajm-control-job-size+))))

(defun ajm-codec-info-size (s)
  "the bytes of instance S's codec info: ATRAC9 16, MP3 16, M4AAC 8, Opus 4, others none"
  (declare (type u32 s))
  (case (aref *ajm-codec* s) (0 16) (1 16) (2 8) (24 4) (otherwise 0)))
(defun ajm-codec-info (s p)
  "instance S's codec info at P (zeroed by the caller)"
  (declare (type u32 s) (type u64 p))
  (case (aref *ajm-codec* s)
    (1 (mem-write 32 p (aref *ajm-sf-size* s) :le)
       (mem-write 32 (+ p 4) (aref *ajm-sf-frames* s) :le)
       (mem-write 32 (+ p 8) (aref *ajm-sf-size* s) :le)
       (mem-write 32 (+ p 12) (aref *ajm-frame-samples* s) :le))
    (2 (mem-write 32 p (ldb (byte 1 32) (aref *ajm-flags* s)) :le))
    (otherwise nil))
  nil)

;; (info inst result result-size): the result, then the codec's info
(defhle "libSceAjm" "sceAjmBatchJobGetCodecInfo" :ret :i32 :args ((info :addr) (inst :u32) (result :addr) (rsize :usize))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (let ((s (ajm-find (wrap 32 inst))))
        (if (= s +ajm-instances+)
            (ajm-result result rsize +ajm-result-invalid-parameter+)
            (progn (ajm-result result rsize 0)
                   (when (and (/= result 0) (>= rsize (+ 8 (ajm-codec-info-size s))))
                     (ajm-codec-info s (+ result 8)))))
        (ajm-job info +ajm-run-job-size+))))

(defun ajm-samples (s outsize)
  "instance S's samples a decode gives into OUTSIZE bytes (whole frames, within the gapless total),
   the gapless state and the count decoded moved on by them -> the samples"
  (declare (type u32 s) (type u64 outsize))
  (let* ((n (floor outsize (ajm-frame-bytes s))) (lim (ajm-limited-p s)))
    (declare (type u64 n))
    (when lim (setq n (min n (aref *ajm-cur-total* s))))
    (when lim (setf (aref *ajm-cur-total* s) (- (aref *ajm-cur-total* s) n)))
    (when (> n 0) (setf (aref *ajm-cur-skipped* s) (aref *ajm-cur-skip* s)))
    (setf (aref *ajm-decoded* s) (+ (aref *ajm-decoded* s) n))
    n))

(defun ajm-decode (s in insize out outsize result)
  "instance S's decode of INSIZE bytes into OUTSIZE at OUT: silence; the result, stream and frames"
  (declare (type u32 s) (type u64 in insize out outsize result) (ignorable in))
  (let* ((fb (ajm-frame-bytes s)) (n (if (= out 0) 0 (ajm-samples s outsize))))
    (declare (type u64 fb n))
    (when (> n 0) (ajm-zero out (* n fb)))
    (ajm-result result 32 0)
    (when (/= result 0)
      (mem-write 32 (+ result 8) (min insize #x7FFFFFFF) :le)
      (mem-write 32 (+ result 12) (* n fb) :le)
      (mem-write 64 (+ result 16) (aref *ajm-decoded* s) :le)
      (mem-write 32 (+ result 24) (if (or (> insize 0) (> n 0)) 1 0) :le))
    nil))

;; (info inst input input-size output output-size result): RESULT is the seventh argument
(defhle "libSceAjm" "sceAjmBatchJobDecode" :ret :i32 :args ((info :addr) (inst :u32) (in :addr) (insize :usize) (out :addr) (outsize :usize) (result-arg :addr))
  (let ((result (stack-arg 0)) (s (ajm-find (wrap 32 inst))))
    (cond ((= info 0) +ajm-error-invalid-parameter+)
          (t (if (= s +ajm-instances+)
                 (ajm-result result 32 +ajm-result-invalid-parameter+)
                 (ajm-decode s in insize out outsize result))
             (ajm-job info +ajm-run-job-size+)))))

;;; ---- the general jobs: control and run, with sidebands chosen by flags -----------------------------
;;; A job's flags ([KYTYPS5] ajm.cpp): bit 11 the codec info, 12 several frames, 13 reset, 14
;;; initialize, 15 and 16 resample parameters (8 and 12 bytes of sideband input), 44 the resample
;;; info, 45 gapless decode (8 bytes of sideband input on a control), 46 the format, 47 the stream.
;;; The sideband output: the result, then, each when asked and when it fits, in this order: the codec
;;; info, the resample info (ratio f32, samples s32, 32 reserved bytes: 40), the gapless state (8),
;;; the format (channels, channel mask, sample rate, encoding, bit rate, reserved: 24), the stream
;;; (16), the frames (8). The format's channel masks by channels: 4, 3, 7, #x33, #x607, #x60F, #x70F,
;;; #x63F. There is no resampler: a ratio is taken, kept nowhere, and its info reads 1.0.

(defun ajm-channel-mask (c)
  (declare (type u64 c))
  (case c (1 4) (2 3) (3 7) (4 #x33) (5 #x607) (6 #x60F) (7 #x70F) (8 #x63F) (otherwise 0)))

(defun ajm-sideband (s flags out size consumed produced frames r)
  "instance S's sideband output of SIZE bytes at OUT for a job of FLAGS, result R"
  (declare (type u32 s) (type u64 flags out size consumed produced frames r))
  (when (/= out 0)
    (ajm-result out size r)
    (let ((at 8) (ch (ldb (byte 7 0) (aref *ajm-flags* s))))
      (declare (type u64 at))
      (when (= ch 0) (setq ch 2))
      (when (logbitp 11 flags)
        (let ((n (ajm-codec-info-size s)))
          (when (<= (+ at n) size) (ajm-codec-info s (+ out at)) (setq at (+ at n)))))
      (when (and (logbitp 44 flags) (<= (+ at 40) size))
        (mem-write 32 (+ out at) #x3F800000 :le)
        (setq at (+ at 40)))
      (when (and (logbitp 45 flags) (<= (+ at 8) size))
        (mem-write 32 (+ out at) (aref *ajm-cur-total* s) :le)
        (mem-write 16 (+ out at 4) (aref *ajm-cur-skip* s) :le)
        (mem-write 16 (+ out at 6) (aref *ajm-cur-skipped* s) :le)
        (setq at (+ at 8)))
      (when (and (logbitp 46 flags) (<= (+ at 24) size))
        (mem-write 32 (+ out at) ch :le)
        (mem-write 32 (+ out at 4) (ajm-channel-mask ch) :le)
        (mem-write 32 (+ out at 8) (if (= (aref *ajm-rate* s) 0) 48000 (aref *ajm-rate* s)) :le)
        (mem-write 32 (+ out at 12) (ldb (byte 3 7) (aref *ajm-flags* s)) :le)
        (setq at (+ at 24)))
      (when (and (logbitp 47 flags) (<= (+ at 16) size))
        (mem-write 32 (+ out at) (min consumed #x7FFFFFFF) :le)
        (mem-write 32 (+ out at 4) (min produced #x7FFFFFFF) :le)
        (mem-write 64 (+ out at 8) (aref *ajm-decoded* s) :le)
        (setq at (+ at 16)))
      (when (and (logbitp 12 flags) (<= (+ at 8) size))
        (mem-write 32 (+ out at) frames :le))))
  nil)

(defun ajm-control (s flags in insize)
  "a control job of FLAGS on instance S with INSIZE bytes of sideband input at IN -> its result"
  (declare (type u32 s) (type u64 flags in insize))
  (let ((r 0) (p in) (n insize))
    (declare (type u64 r p n))
    (when (logbitp 45 flags)
      (if (or (= p 0) (< n 8))
          (setq r +ajm-result-invalid-parameter+)
          (progn (setf (aref *ajm-gl-total* s) (mem-read 32 p :le) (aref *ajm-gl-skip* s) (mem-read 16 (+ p 4) :le))
                 (when (or (logbitp 13 flags)
                           (and (= (aref *ajm-cur-total* s) 0) (= (aref *ajm-cur-skip* s) 0)
                                (= (aref *ajm-cur-skipped* s) 0)))
                   (ajm-gapless-reset s))
                 (setq p (+ p 8) n (- n 8)))))
    (when (and (= r 0) (logbitp 15 flags))
      (if (or (= p 0) (< n 8) (not (logbitp 12 (aref *ajm-flags* s))))
          (setq r +ajm-result-invalid-parameter+)
          (setq p (+ p 8) n (- n 8))))
    (when (and (= r 0) (logbitp 16 flags))
      (if (or (= p 0) (< n 12) (not (logbitp 12 (aref *ajm-flags* s))))
          (setq r +ajm-result-invalid-parameter+)
          (setq p (+ p 12) n (- n 12))))
    (when (and (= r 0) (logbitp 13 flags))
      (ajm-gapless-reset s)
      (setf (aref *ajm-decoded* s) 0))
    (when (and (= r 0) (logbitp 14 flags))
      (ajm-gapless-reset s)
      (setf (aref *ajm-decoded* s) 0)
      (when (and (= (aref *ajm-codec* s) +ajm-codec-at9+) (or (= p 0) (< n 4) (= (ajm-at9-config s p) 0)))
        (setq r +ajm-result-invalid-parameter+)))
    r))

;; (info inst flags sideband-in in-size sideband-out out-size): OUT-SIZE the seventh argument
(defhle "libSceAjm" "sceAjmBatchJobControl" :ret :i32 :args ((info :addr) (inst :u32) (flags :u64) (in :addr) (insize :usize) (out :addr) (sideband-output-size :usize))
  (let ((outsize (stack-arg 0)) (s (ajm-find (wrap 32 inst))))
    (cond ((= info 0) +ajm-error-invalid-parameter+)
          (t (if (= s +ajm-instances+)
                 (ajm-result out outsize +ajm-result-invalid-parameter+)
                 (ajm-sideband s flags out outsize 0 0 0 (ajm-control s flags in insize)))
             (ajm-job info +ajm-control-job-size+)))))

;; a decode run over buffers (AjmBuffer: address, size; 16 bytes each) on instance S: all the input
;; consumed, the outputs filled with silence in order; the sideband of FLAGS
(defun ajm-split (s flags ins nin outs nout sb sbsize)
  (declare (type u32 s) (type u64 flags ins nin outs nout sb sbsize))
  (if (= s +ajm-instances+)
      (ajm-result sb sbsize +ajm-result-invalid-parameter+)
      (let ((total-in 0) (total-out 0) (fb (ajm-frame-bytes s)))
        (declare (type u64 total-in total-out fb))
        (when (/= ins 0) (dotimes (i nin) (setq total-in (+ total-in (mem-read 64 (+ ins (* 16 i) 8) :le)))))
        (when (/= outs 0) (dotimes (i nout) (setq total-out (+ total-out (mem-read 64 (+ outs (* 16 i) 8) :le)))))
        (let* ((n (ajm-samples s total-out)) (left (* n fb)))
          (declare (type u64 n left))
          (when (/= outs 0)
            (dotimes (i nout)
              (let* ((a (mem-read 64 (+ outs (* 16 i)) :le)) (k (min left (mem-read 64 (+ outs (* 16 i) 8) :le))))
                (when (/= a 0) (ajm-zero a k))
                (setq left (- left k)))))
          (ajm-sideband s flags sb sbsize total-in (* n fb) (if (or (> total-in 0) (> n 0)) 1 0) 0))))
  nil)
(defun ajm-run (info inst flags in insize out outsize sb sbsize)
  "a run job over one input and one output buffer"
  (declare (type u64 info inst flags in insize out outsize sb sbsize))
  (let ((s (ajm-find (wrap 32 inst))))
    (cond ((= info 0) +ajm-error-invalid-parameter+)
          ((= s +ajm-instances+) (ajm-result sb sbsize +ajm-result-invalid-parameter+) (ajm-job info +ajm-run-job-size+))
          (t (let* ((fb (ajm-frame-bytes s)) (n (if (= out 0) 0 (ajm-samples s outsize))))
               (declare (type u64 fb n))
               (when (> n 0) (ajm-zero out (* n fb)))
               (ajm-sideband s flags sb sbsize insize (* n fb) (if (or (> insize 0) (> n 0)) 1 0) 0))
             (ajm-job info +ajm-run-job-size+)))))

;; (info inst flags in-buffers in-count out-buffers out-count sideband-out out-size): the last three
;; on the stack
(defhle "libSceAjm" "sceAjmBatchJobRunSplit" :ret :i32 :args ((info :addr) (inst :u32) (flags :u64) (ins :addr) (nin :usize) (outs :addr) (output-buffers-num :usize) (sideband-output :addr) (sideband-output-size :usize))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (progn (ajm-split (ajm-find (wrap 32 inst)) flags ins nin outs (stack-arg 0) (stack-arg 1) (stack-arg 2))
             (ajm-job info (+ 32 (* 16 (+ nin (stack-arg 0))))))))

;; the error's text: a string of the library's own (a block of the kernel's range, made once),
;; whatever the error, as [KYTYPS5] answers "AJM"
(declaim (type u64 *ajm-strerror*))
(defparameter *ajm-strerror* 0)
(defhle "libSceAjm" "sceAjmStrError" :ret :addr :args ((err :i32))
  (when (= *ajm-strerror* 0)
    (setq *ajm-strerror* (kmem-alloc 16 16))
    (mem-write 32 *ajm-strerror* #x004D4A41 :le))      ; "AJM"
  *ajm-strerror*)

;;; ---- the other jobs ------------------------------------------------------------------------------
;;; Facts from [KYTYPS5] src/libs/ajm.cpp and [ANYPS5] core/libs/prx/libSceAjm.native/src/Ajm.cpp:
;;; the single and split decodes are runs with the stream sideband (24 bytes); the gapless, format
;;; and resample-info queries runs with only that sideband; clear-context a control job resetting
;;; the instance; the statistics' sideband (24 bytes) zeroed ([ANYPS5]; [KYTYPS5]'s job of 88
;;; bytes); an encode ([KYTYPS5]) zeroes its output and reports all its input consumed and all its
;;; output written; a resample ratio must be finite and above 0 (INVALID_PARAMETER) and its job is
;;; 72 bytes ([KYTYPS5]).

(defconstant +ajm-error-invalid-flags+ #x8093000C)
(defconstant +ajm-error-malformed-batch+ #x80930011)
(defconstant +ajm-error-invalid-address+ #x80930016)

(defhle "libSceAjm" "sceAjmMemoryRegister" :ret :i32 :args ((ctx :u32) (p :addr) (pages :usize)) 0)
(defhle "libSceAjm" "sceAjmMemoryUnregister" :ret :i32 :args ((ctx :u32) (p :addr)) 0)
(defhle "libSceAjm" "sceAjmInstanceCodecType" :ret :u32 :args ((inst :u32)) (ash (wrap 32 inst) -14))

(defhle "libSceAjm" "sceAjmBatchJobClearContext" :ret :i32 :args ((info :addr) (inst :u32) (result :addr))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (let ((s (ajm-find (wrap 32 inst))))
        (ajm-result result 8 (if (= s +ajm-instances+) +ajm-result-invalid-parameter+ (ajm-control s (ash 1 13) 0 0)))
        (ajm-job info +ajm-control-job-size+))))
;; (info inst input input-size output output-size result)
(defhle "libSceAjm" "sceAjmBatchJobDecodeSingle" :ret :i32 :args ((info :addr) (inst :u32) (in :addr) (insize :usize) (out :addr) (outsize :usize) (result :addr))
  (ajm-run info inst (ash 1 47) in insize out outsize (stack-arg 0) 24))
;; (info inst flags input input-size output output-size sideband sideband-size)
(defhle "libSceAjm" "sceAjmBatchJobRun" :ret :i32 :args ((info :addr) (inst :u32) (flags :u64) (in :addr) (insize :usize) (out :addr) (data-output-size :usize) (sideband-output :addr) (sideband-output-size :usize))
  (ajm-run info inst flags in insize out (stack-arg 0) (stack-arg 1) (stack-arg 2)))
;; (info inst in-buffers in-count out-buffers out-count result)
(defhle "libSceAjm" "sceAjmBatchJobDecodeSplit" :ret :i32 :args ((info :addr) (inst :u32) (ins :addr) (nin :usize) (outs :addr) (nout :usize) (result :addr))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (progn (ajm-split (ajm-find (wrap 32 inst)) (ash 1 47) ins nin outs nout (stack-arg 0) 24)
             (ajm-job info (+ 32 (* 16 (+ nin nout)))))))
(defhle "libSceAjm" "sceAjmBatchJobGetGaplessDecode" :ret :i32 :args ((info :addr) (inst :u32) (result :addr))
  (ajm-run info inst (ash 1 45) 0 0 0 0 result 16))
(defhle "libSceAjm" "sceAjmBatchJobGetInfo" :ret :i32 :args ((info :addr) (inst :u32) (result :addr))
  (ajm-run info inst (ash 1 46) 0 0 0 0 result 32))
(defhle "libSceAjm" "sceAjmBatchJobGetResampleInfo" :ret :i32 :args ((info :addr) (inst :u32) (result :addr))
  (ajm-run info inst (ash 1 44) 0 0 0 0 result 48))
;; (info, the interval in XMM0, result)
(defhle "libSceAjm" "sceAjmBatchJobGetStatistics" :ret :i32 :args ((info :addr) (interval :f32) (result :addr))
  (if (= info 0)
      +ajm-error-invalid-parameter+
      (progn (when (/= result 0) (ajm-zero result 24)) (ajm-job info 88))))
;; (info inst pcm pcm-size out out-size result)
(defhle "libSceAjm" "sceAjmBatchJobEncode" :ret :i32 :args ((info :addr) (inst :u32) (in :addr) (insize :usize) (out :addr) (outsize :usize) (result-arg :addr))
  (let ((result (stack-arg 0)) (s (ajm-find (wrap 32 inst))))
    (cond ((= info 0) +ajm-error-invalid-parameter+)
          (t (when (and (/= out 0) (/= outsize 0)) (ajm-zero out outsize))
             (ajm-result result 32 (if (= s +ajm-instances+) +ajm-result-invalid-parameter+ 0))
             (when (/= result 0)
               (mem-write 32 (+ result 8) (min insize #x7FFFFFFF) :le)
               (mem-write 32 (+ result 12) (min outsize #x7FFFFFFF) :le)
               (mem-write 64 (+ result 16) outsize :le)
               (mem-write 32 (+ result 24) (if (or (/= insize 0) (/= outsize 0)) 1 0) :le))
             (ajm-job info +ajm-run-job-size+)))))

(defun ajm-ratio-ok (r)
  "an f32's bits R: finite and above 0"
  (declare (type u64 r))
  (and (/= (logand r #x7F800000) #x7F800000) (= (ldb (byte 1 31) r) 0) (/= (logand r #x7FFFFFFF) 0)))
(defun ajm-resample-job (info inst result)
  (declare (type u64 info inst result))
  (let ((s (ajm-find (wrap 32 inst))))
    (ajm-result result 8 (if (= s +ajm-instances+) +ajm-result-invalid-parameter+ 0))
    (ajm-job info 72)))
;; (info inst, the ratio in XMM0, flags, result)
(defhle "libSceAjm" "sceAjmBatchJobSetResampleParameters" :ret :i32 :args ((info :addr) (inst :u32) (ratio :f32) (flags :u32) (result :addr))
  (if (or (= info 0) (not (ajm-ratio-ok (ldb (byte 32 0) (hle-xmm 0)))))
      +ajm-error-invalid-parameter+
      (ajm-resample-job info inst result)))
;; (info inst, the start ratio and its change a sample in XMM0 and XMM1, flags, result)
(defhle "libSceAjm" "sceAjmBatchJobSetResampleParametersEx" :ret :i32 :args ((info :addr) (inst :u32) (ratio-start :f32) (ratio-change-per-sample :f32) (flags :u32) (result :addr))
  (if (or (= info 0) (not (ajm-ratio-ok (ldb (byte 32 0) (hle-xmm 0))))
          (= (logand (ldb (byte 32 0) (hle-xmm 1)) #x7F800000) #x7F800000))
      +ajm-error-invalid-parameter+
      (ajm-resample-job info inst result)))

;;; ---- parsers --------------------------------------------------------------------------------------

;; (config *info): AjmDecAt9ConfigDataInfo {u32 channels, sample rate, frame samples, super frame
;; samples, super frame size}; the channels by the configuration index 1, 2, 2, 6, 8, 4 (LibAtrac9's
;; channel configurations as remembered, *unverified*, as the fields above)
(defhle "libSceAjm" "sceAjmDecAt9ParseConfigData" :ret :i32 :args ((cfg :addr) (info :addr))
  (if (or (= cfg 0) (= info 0))
      +ajm-error-invalid-parameter+
      (let* ((v (logior (ash (mem-read 8 (+ cfg 1)) 16) (ash (mem-read 8 (+ cfg 2)) 8) (mem-read 8 (+ cfg 3))))
             (rate (ldb (byte 4 20) v)) (chcfg (ldb (byte 3 17) v)) (fbytes (+ 1 (ldb (byte 11 5) v)))
             (sf (ldb (byte 2 3) v)) (pow (if (< (mod rate 8) 2) 6 (if (< (mod rate 8) 5) 7 8))))
        (if (or (/= (mem-read 8 cfg) #xFE) (logbitp 16 v) (> chcfg 5))
            +ajm-error-invalid-parameter+
            (progn (mem-write 32 info (case chcfg (0 1) (3 6) (4 8) (5 4) (otherwise 2)) :le)
                   (mem-write 32 (+ info 4) (ajm-at9-rate rate) :le)
                   (mem-write 32 (+ info 8) (ash 1 pow) :le)
                   (mem-write 32 (+ info 12) (ash 1 (+ pow sf)) :le)
                   (mem-write 32 (+ info 16) (ash fbytes sf) :le)
                   0)))))

;; an MPEG audio version's (0 2.5, 2 v2, 3 v1) rate by index, and bit rate (kbit/s) by index, layer III
(defun ajm-mp3-rate (ver i)
  (declare (type u64 ver i))
  (if (= i 3) 0 (case ver (3 (case i (0 44100) (1 48000) (t 32000))) (2 (case i (0 22050) (1 24000) (t 16000)))
                  (0 (case i (0 11025) (1 12000) (t 8000))) (otherwise 0))))
(defun ajm-mp3-kbps (ver i)
  (declare (type u64 ver i))
  (cond ((or (= i 0) (= i 15) (= ver 1)) 0)
        ((= ver 3) (case i (1 32) (2 40) (3 48) (4 56) (5 64) (6 80) (7 96) (8 112) (9 128) (10 160) (11 192)
                     (12 224) (13 256) (otherwise 320)))
        ((= ver 0) (cond ((> i 9) 0) ((= i 9) 80) (t (* 8 i))))
        (t (case i (9 80) (10 96) (11 112) (12 128) (13 144) (14 160) (otherwise (* 8 i))))))
(defun ajm-be32 (p) (declare (type u64 p))
  (logior (ash (mem-read 8 p) 24) (ash (mem-read 8 (+ p 1)) 16) (ash (mem-read 8 (+ p 2)) 8) (mem-read 8 (+ p 3))))

;; (stream size parse-ofl *frame): AjmDecMp3ParseFrame {u64 frame size, u32 channels, samples a
;; channel, bit rate, sample rate, encoder delay, frames, total samples, ofl type}: a layer III
;; header ([ANYPS5]: the 2.5 rates, its kbit/s to 80); with PARSE-OFL a Xing/Info tag after the side
;; information (frames, and a LAME tag's delay and padding: total samples, delay = samples + delay +
;; 529, ofl type 1); VBRI and the others not read (ofl type 0)
(defhle "libSceAjm" "sceAjmDecMp3ParseFrame" :ret :i32 :args ((st :addr) (size :u32) (ofl :i32) (frame :addr))
  (if (or (= st 0) (< (wrap 32 size) 4) (= frame 0))
      +ajm-error-invalid-parameter+
      (let* ((h (ajm-be32 st)) (ver (ldb (byte 2 19) h)) (layer (ldb (byte 2 17) h))
             (rate (ajm-mp3-rate ver (ldb (byte 2 10) h))) (br (* 1000 (ajm-mp3-kbps ver (ldb (byte 4 12) h)))))
        (if (or (/= (ash h -21) #x7FF) (/= layer 1) (= rate 0) (= br 0))
            +ajm-error-invalid-parameter+
            (let* ((v1 (= ver 3)) (mono (= (ldb (byte 2 6) h) 3)) (spc (if v1 1152 576))
                   (fsize (+ (floor (* (if v1 144 72) br) rate) (ldb (byte 1 9) h)))
                   (end (min (wrap 32 size) fsize))
                   (tag (+ (if (= (ldb (byte 1 16) h) 0) 6 4) (if v1 (if mono 17 32) (if mono 9 17)))))
              (mem-write 64 frame fsize :le)
              (mem-write 32 (+ frame 8) (if mono 1 2) :le)
              (mem-write 32 (+ frame 12) spc :le)
              (mem-write 32 (+ frame 16) br :le)
              (mem-write 32 (+ frame 20) rate :le)
              (dotimes (k 4) (mem-write 32 (+ frame 24 (* 4 k)) 0 :le))
              (when (and (/= (wrap 32 ofl) 0) (<= (+ tag 8) end)
                         (let ((w (ajm-be32 (+ st tag)))) (or (= w #x58696E67) (= w #x496E666F))))   ; Xing, Info
                (let* ((fl (mem-read 8 (+ st tag 7))) (f (+ tag 8)) (frames 0) (ok 1))
                  (when (logbitp 0 fl)
                    (if (> (+ f 4) end) (setq ok 0) (progn (setq frames (ajm-be32 (+ st f))) (setq f (+ f 4)))))
                  (when (= ok 1)
                    (mem-write 32 (+ frame 28) frames :le)
                    (when (logbitp 1 fl) (setq f (+ f 4)))
                    (when (logbitp 2 fl) (setq f (+ f 100)))
                    (when (logbitp 3 fl) (setq f (+ f 4)))
                    (when (and (<= (+ f 24) end) (= (ajm-be32 (+ st f)) #x4C414D45))                  ; LAME
                      (let* ((b1 (mem-read 8 (+ st f 21))) (b2 (mem-read 8 (+ st f 22))) (b3 (mem-read 8 (+ st f 23)))
                             (delay (logior (ash b1 4) (ash b2 -4))) (pad (logior (ash (logand b2 15) 8) b3))
                             (all (* frames spc)))
                        (when (and (logbitp 0 fl) (> frames 0))
                          (mem-write 32 (+ frame 32) (if (> all (+ delay pad)) (min #xFFFFFFFF (- all delay pad)) 0) :le))
                        (mem-write 32 (+ frame 24) (+ spc delay 529) :le)
                        (mem-write 32 (+ frame 36) 1 :le))))))
              0)))))

;;; ---- Wwise Vorbis: the header packet ------------------------------------------------------------
;;; [ANYPS5] Export.cpp: the parameter (72 bytes): u64 size (72), s32 channels, u32 rate, s32 bytes
;;; a second, s32 short and long block exponents, reserved, the setup packet and its size, the output,
;;; its capacity, the size written (u64 at 64). The output: five u16 lengths (0, 30, 16, the setup's
;;; first part (its u16 at 7), the rest), then Vorbis's identification header (30 bytes) and comment
;;; header (16, empty), then the setup packet. Errors #x8A6E0001 parameter, 2 size, 3 output too
;;; small, 4 setup.

(defun ajm-copy (dst src n)
  (declare (type u64 dst src n))
  (dotimes (i (floor n 8)) (mem-write 64 (+ dst (* 8 i)) (mem-read 64 (+ src (* 8 i)) :le) :le))
  (dotimes (i (mod n 8)) (let ((k (+ (* 8 (floor n 8)) i))) (mem-write 8 (+ dst k) (mem-read 8 (+ src k)))))
  nil)
(defun ajm-vorbis-start (p type)
  "a Vorbis header's type byte and \"vorbis\" at P"
  (declare (type u64 p type))
  (mem-write 8 p type)
  (mem-write 32 (+ p 1) #x62726F76 :le)    ; "vorb"
  (mem-write 16 (+ p 5) #x7369 :le)        ; "is"
  nil)
(defhle "libSceAjm" "sceAjmDecWVorbisCreateHeaderPacket" :ret :i32 :args ((p :addr))
  (if (= p 0)
      #x8A6E0001
      (let* ((bps (sext 32 (mem-read 32 (+ p 16) :le))) (se (mem-read 32 (+ p 20) :le)) (le (mem-read 32 (+ p 24) :le))
             (setup (mem-read 64 (+ p 32) :le)) (ssize (mem-read 64 (+ p 40) :le))
             (out (mem-read 64 (+ p 48) :le)) (cap (mem-read 64 (+ p 56) :le)))
        (cond ((/= (mem-read 64 p :le) 72) #x8A6E0002)
              ((< bps 0) #x8A6E0001)
              ((< (ash 1 (logand se 31)) 64) #x8A6E0001)
              ((or (< (sext 32 le) (sext 32 se)) (> (ash 1 (logand le 31)) 8192)) #x8A6E0001)
              ((= setup 0) #x8A6E0001)
              ((or (< ssize 9) (> ssize #x1FFFE)) #x8A6E0004)
              ((= out 0) #x8A6E0001)
              ((or (< cap 56) (> ssize (- cap 56))) #x8A6E0003)
              (t (let ((part1 (mem-read 16 (+ setup 7) :le)))
                   (if (or (> part1 ssize) (> (- ssize part1) #xFFFF))
                       #x8A6E0004
                       (progn (mem-write 16 out 0 :le) (mem-write 16 (+ out 2) 30 :le) (mem-write 16 (+ out 4) 16 :le)
                              (mem-write 16 (+ out 6) part1 :le) (mem-write 16 (+ out 8) (- ssize part1) :le)
                              (ajm-vorbis-start (+ out 10) 1)
                              (mem-write 32 (+ out 17) 0 :le)
                              (mem-write 8 (+ out 21) (logand (mem-read 32 (+ p 8) :le) #xFF))
                              (mem-write 32 (+ out 22) (mem-read 32 (+ p 12) :le) :le)
                              (mem-write 32 (+ out 26) 0 :le)
                              (mem-write 32 (+ out 30) (wrap 32 (* 8 bps)) :le)
                              (mem-write 32 (+ out 34) 0 :le)
                              (mem-write 8 (+ out 38) (logior (logand se 15) (ash (logand le 15) 4)))
                              (mem-write 8 (+ out 39) 1)
                              (ajm-vorbis-start (+ out 40) 3)
                              (mem-write 64 (+ out 47) 0 :le)
                              (mem-write 8 (+ out 55) 1)
                              (ajm-copy (+ out 56) setup ssize)
                              (mem-write 64 (+ p 64) (+ 56 ssize) :le)
                              0))))))))
;; the setup packet (56 bytes: u64 size, s32 channels, reserved, input, its size, output, capacity,
;; size written): its checks; the rewrite of Wwise's setup into Vorbis's is not known (no source
;; does it): nothing written, 0 bytes
(defhle "libSceAjm" "sceAjmDecWVorbisCreateSetupPacket" :ret :i32 :args ((p :addr))
  (cond ((= p 0) #x8A6E0001)
        ((/= (mem-read 64 p :le) 56) #x8A6E0002)
        ((or (logbitp 31 (mem-read 32 (+ p 8) :le)) (= (mem-read 64 (+ p 16) :le) 0) (= (mem-read 64 (+ p 32) :le) 0)) #x8A6E0001)
        (t (mem-write 64 (+ p 48) 0 :le) 0)))

;;; ---- the driver's queries ([ANYPS5] DriverQueries.cpp): their checks; what the driver answers is
;;; not known: 0 (no failed instance, an empty log; an instance size of 0)

(defun ajm-flags-bad (f)
  (declare (type u64 f))
  (or (>= (logand f #x380) #x180) (= (logand f #x2400) #x2000) (/= (logand f #xF0000000FFFFC000) 0)))
(defhle "libSceAjm" "sceAjmInstanceAvailable" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64))
  (if (ajm-flags-bad flags) +ajm-error-invalid-flags+ 0))
(defhle "libSceAjm" "sceAjmInstanceGetSize" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64))
  (if (ajm-flags-bad flags) +ajm-error-invalid-flags+ 0))
(defhle "libSceAjm" "#L4o2CcMrej0" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64))
  (if (ajm-flags-bad flags) +ajm-error-invalid-flags+ 0))
(defhle "libSceAjm" "sceAjmInstanceExtend" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64))
  (if (ajm-flags-bad flags) +ajm-error-invalid-flags+ 0))
(defhle "libSceAjm" "sceAjmInstanceSwitch" :ret :i32 :args ((ctx :u32) (codec :u32) (flags :u64))
  (if (ajm-flags-bad flags) +ajm-error-invalid-flags+ 0))
(defhle "libSceAjm" "sceAjmInstanceGetInfo" :ret :i32 :args ((ctx :u32) (inst :u32) (info :addr))
  (let ((s (ajm-find (wrap 32 inst))))
    (cond ((/= (wrap 32 ctx) 1) +ajm-error-invalid-context+)
          ((or (= info 0) (= s +ajm-instances+)) +ajm-error-invalid-parameter+)
          (t (ajm-zero info 32)
             (mem-write 32 info (aref *ajm-codec* s) :le)
             (mem-write 64 (+ info 8) (aref *ajm-flags* s) :le)
             (mem-write 64 (+ info 16) (aref *ajm-decoded* s) :le)
             0))))
(defhle "libSceAjm" "sceAjmBatchInfo" :ret :i32 :args ((ctx :u32) (batch :u32) (info :addr))
  (cond ((/= (wrap 32 ctx) 1) +ajm-error-invalid-context+)
        ((= info 0) +ajm-error-invalid-parameter+)
        (t (ajm-zero info 16) 0)))
(defhle "libSceAjm" "sceAjmBatchCheck" :ret :i32 :args ((ctx :u32) (batch :u32))
  (if (/= (wrap 32 ctx) 1) +ajm-error-invalid-context+ 0))
(defhle "libSceAjm" "sceAjmGetFailedInstance" :ret :i32 :args ((ctx :u32) (failed :addr)) (if (= failed 0) +ajm-error-invalid-parameter+ 0))
(defhle "libSceAjm" "#C9OkCmquEAw" :ret :i32 :args ((ctx :u32) (failed :addr)) (if (= failed 0) +ajm-error-invalid-parameter+ 0))
(defhle "libSceAjm" "sceAjmTelemetryGetLog" :ret :i32 :args ((ctx :u32) (a :u64) (out :addr))
  (if (= out 0) +ajm-error-invalid-parameter+ 0))
(defhle "libSceAjm" "#ZxKlYE345VA" :ret :i32 :args ((ctx :u32) (a :u64) (out :addr))
  (if (= out 0) +ajm-error-invalid-parameter+ 0))
(defhle "libSceAjm" "sceAjmBatchGetLog" :ret :i32 :args ((ctx :u32) (size :u32) (buf :addr) (out :addr))
  (if (or (> (wrap 32 size) 5000) (= buf 0) (= out 0)) +ajm-error-invalid-parameter+ 0))

;;; ---- the console's batch buffer --------------------------------------------------------------------
;;; The batch a game builds inline (sceAjmBatchJob*BufferRa, sceAjmBatchJobInlineBuffer) and starts
;;; with sceAjmBatchStartBuffer has the console's layout ([ANYPS5] Ajm.cpp's notes): chunks of two
;;; words, the first holding the kind in bits 0..3 (with bit 4 an output buffer: #x11 run, #x12
;;; control) and a payload in bits 6..25, the second a size; a buffer chunk then has its u64 address
;;; (16 bytes). Kinds: 0 job (payload the instance, size the bytes of the job's chunks after it), 1 run
;;; input, 2 control input, 3 control flags and 4 run flags (payload flags bits 32..51, second word
;;; bits 0..31), 6 return address, 7 inline data (its size, 8-aligned, of bytes after it), 17 run
;;; output, 18 control output. A builder keeps the first word's other bits as they were. A job's run
;;; flags are masked by #x0000E00000001FFF, control flags by #x000060000000E7FF; instance #x80000
;;; is the statistics. A start runs the jobs (as the jobs above: here, at the start); a refused
;;; batch: MALFORMED_BATCH #x80930011, a buffer of a size with no address INVALID_ADDRESS
;;; #x80930016, the error (code, job, offset in the job, return address) filled.

(defun ajm-words (at keep low word)
  "a chunk's two words at AT, the first's KEEP bits kept -> past them"
  (declare (type u64 at keep low word))
  (mem-write 32 at (logior (logand (mem-read 32 at :le) keep) low) :le)
  (mem-write 32 (+ at 4) (wrap 32 word) :le)
  (+ at 8))
(defun ajm-chunk-buffer (at kind addr size)
  (declare (type u64 at kind addr size))
  (let ((at (ajm-words at #xFFFFFFE0 kind size))) (mem-write 64 at addr :le) (+ at 8)))
(defun ajm-chunk-flags (at kind flags)
  (declare (type u64 at kind flags))
  (ajm-words at #xFC000000 (logior kind (ash (ldb (byte 20 32) flags) 6)) (ldb (byte 32 0) flags)))
(defun ajm-chunk-begin (job ra)
  (declare (type u64 job ra))
  (if (= ra 0) (+ job 8) (ajm-chunk-buffer (+ job 8) 6 ra 0)))
(defun ajm-chunk-end (job end inst)
  (declare (type u64 job end inst))
  (ajm-words job #xFC000000 (ash (logand inst #xFFFFF) 6) (- end job 8))
  end)

;; (position inst flags sideband-in its-size sideband-out its-size return-address)
(defhle "libSceAjm" "sceAjmBatchJobControlBufferRa" :ret :addr :args ((pos :addr) (inst :u32) (flags :u64) (in :addr) (insize :usize) (out :addr) (sideband-output-size :usize) (return-address :addr))
  (let* ((at (ajm-chunk-begin pos (stack-arg 1)))
         (at (ajm-chunk-buffer at 2 in insize))
         (at (ajm-chunk-flags at 3 (logand flags #x000060000000E7FF)))
         (at (ajm-chunk-buffer at 18 out (stack-arg 0))))
    (ajm-chunk-end pos at inst)))
(defun ajm-run-chunks (pos inst flags ins nin outs nout sb sbsize ra)
  "a run job's chunks at POS over buffer lists -> past them"
  (declare (type u64 pos inst flags ins nin outs nout sb sbsize ra))
  (let ((at (ajm-chunk-begin pos ra)))
    (declare (type u64 at))
    (dotimes (i nin) (setq at (ajm-chunk-buffer at 1 (mem-read 64 (+ ins (* 16 i)) :le) (mem-read 64 (+ ins (* 16 i) 8) :le))))
    (setq at (ajm-chunk-flags at 4 (logand flags #x0000E00000001FFF)))
    (dotimes (i nout) (setq at (ajm-chunk-buffer at 17 (mem-read 64 (+ outs (* 16 i)) :le) (mem-read 64 (+ outs (* 16 i) 8) :le))))
    (setq at (ajm-chunk-buffer at 18 sb sbsize))
    (ajm-chunk-end pos at inst)))
;; (position inst flags input its-size output its-size sideband its-size return-address)
(defhle "libSceAjm" "sceAjmBatchJobRunBufferRa" :ret :addr :args ((pos :addr) (inst :u32) (flags :u64) (in :addr) (insize :usize) (out :addr) (data-output-size :usize) (sideband-output :addr) (sideband-output-size :usize) (return-address :addr))
  (let* ((at (ajm-chunk-begin pos (stack-arg 3)))
         (at (ajm-chunk-buffer at 1 in insize))
         (at (ajm-chunk-flags at 4 (logand flags #x0000E00000001FFF)))
         (at (ajm-chunk-buffer at 17 out (stack-arg 0)))
         (at (ajm-chunk-buffer at 18 (stack-arg 1) (stack-arg 2))))
    (ajm-chunk-end pos at inst)))
;; (position inst flags in-buffers in-count out-buffers out-count sideband its-size return-address)
(defhle "libSceAjm" "sceAjmBatchJobRunSplitBufferRa" :ret :addr :args ((pos :addr) (inst :u32) (flags :u64) (ins :addr) (nin :usize) (outs :addr) (output-buffers-num :usize) (sideband-output :addr) (sideband-output-size :usize) (return-address :addr))
  (ajm-run-chunks pos inst flags ins nin outs (stack-arg 0) (stack-arg 1) (stack-arg 2) (stack-arg 3)))
;; (position data size *address): the data inline -> past it
(defhle "libSceAjm" "sceAjmBatchJobInlineBuffer" :ret :addr :args ((pos :addr) (data :addr) (size :usize) (outaddr :addr))
  (let ((n (logand (+ size 7) (lognot 7))))
    (ajm-words pos #xFFFFFFE0 7 n)
    (ajm-copy (+ pos 8) data size)
    (when (/= outaddr 0) (mem-write 64 outaddr (+ pos 8) :le))
    (+ pos 8 n)))

;; one console job at JOB (chunks to END) checked -> 0, or the error with its offset in *ajm-refusal*;
;; RUN 1: done
(declaim (type u64 *ajm-refusal* *ajm-refusal-ra*))
(defparameter *ajm-refusal* 0)
(defparameter *ajm-refusal-ra* 0)
(defun ajm-console-job (job end run)
  (declare (type u64 job end run))
  (let ((at (+ job 8)) (r 0) (fk 0) (flags 0) (cin 0) (cinsize 0) (sb 0) (sbsize 0)
        (totin 0) (totout 0))
    (declare (type u64 at r fk flags cin cinsize sb sbsize totin totout))
    (setq *ajm-refusal-ra* 0)
    (loop while (and (= r 0) (< at end))
          do (setq *ajm-refusal* (- at job))
             (if (< (- end at) 8)
                 (setq r +ajm-error-malformed-batch+)
                 (let* ((w (mem-read 32 at :le)) (k0 (logand w 15)) (k (if (or (= k0 1) (= k0 2)) (logior k0 (logand w 16)) k0))
                        (size (mem-read 32 (+ at 4) :le)))
                   (cond ((or (= k 3) (= k 4))
                          (if (/= fk 0)
                              (setq r +ajm-error-malformed-batch+)
                              (setq fk k flags (logior (ash (ldb (byte 20 6) w) 32) size) at (+ at 8))))
                         ((< (- end at) 16) (setq r +ajm-error-malformed-batch+))
                         (t (let ((addr (mem-read 64 (+ at 8) :le)))
                              (setq at (+ at 16))
                              (cond ((= k 6) (setq *ajm-refusal-ra* addr))
                                    ((= size 0) nil)
                                    ((= addr 0) (setq r +ajm-error-invalid-address+))
                                    ((= k 1) (setq totin (+ totin size)))
                                    ((= k 17) (setq totout (+ totout size)))
                                    ((= k 2) (setq cin addr cinsize size))
                                    ((= k 18) (setq sb addr sbsize size))
                                    (t nil))))))))
    (when (and (= r 0) (= fk 0)) (setq *ajm-refusal* (- end job) r +ajm-error-malformed-batch+))
    (when (and (= r 0) (= run 1))
      (let* ((inst (ldb (byte 20 6) (mem-read 32 job :le))) (s (ajm-find inst)))
        (cond ((= inst #x80000) (when (/= sb 0) (ajm-zero sb (min sbsize 24))))
              ((= s +ajm-instances+) (ajm-result sb sbsize +ajm-result-invalid-parameter+))
              ((= fk 3) (ajm-sideband s flags sb sbsize 0 0 0 (ajm-control s flags cin cinsize)))
              (t ;; a run: the outputs (in order) silence, as ajm-split
               (let* ((fb (ajm-frame-bytes s)) (n (ajm-samples s totout)) (left (* n fb)) (p (+ job 8)))
                 (declare (type u64 fb n left p))
                 (loop while (< p end)
                       do (let* ((w (mem-read 32 p :le)) (k0 (logand w 15)) (k (if (or (= k0 1) (= k0 2)) (logior k0 (logand w 16)) k0)))
                            (if (or (= k 3) (= k 4))
                                (setq p (+ p 8))
                                (let ((size (mem-read 32 (+ p 4) :le)) (addr (mem-read 64 (+ p 8) :le)))
                                  (when (and (= k 17) (/= addr 0))
                                    (let ((c (min left size))) (ajm-zero addr c) (setq left (- left c))))
                                  (setq p (+ p 16))))))
                 (ajm-sideband s flags sb sbsize totin (* n fb) (if (or (> totin 0) (> n 0)) 1 0) 0))))))
    r))

;; (ctx batch size priority *error *id): the batch checked, then run
(defhle "libSceAjm" "sceAjmBatchStartBuffer" :ret :i32 :args ((ctx :u32) (batch :addr) (size :u32) (prio :i32) (err :addr) (out :addr))
  (cond ((/= (wrap 32 ctx) 1) +ajm-error-invalid-context+)
        ((or (= out 0) (= batch 0)) +ajm-error-invalid-parameter+)
        (t (let ((r (if (= (mod (wrap 32 size) 8) 0) 0 +ajm-error-malformed-batch+)) (bad 0) (end (+ batch (wrap 32 size))))
             (declare (type u64 r bad end))
             (setq *ajm-refusal* 0 *ajm-refusal-ra* 0)
             ;; checked, then run
             (dotimes (run 2)
               (let ((at batch))
                 (declare (type u64 at))
                 (loop while (and (= r 0) (< at end))
                       do (if (< (- end at) 8)
                              (setq r +ajm-error-malformed-batch+ bad at)
                              (let* ((w (mem-read 32 at :le)) (n (mem-read 32 (+ at 4) :le)))
                                (if (> n (- end at 8))
                                    (setq r +ajm-error-malformed-batch+ bad at)
                                    (progn (when (= (logand w 15) 0)
                                             (setq r (ajm-console-job at (+ at 8 n) run))
                                             (when (/= r 0) (setq bad at)))
                                           (setq at (+ at 8 n)))))))))
             (if (/= r 0)
                 (progn (when (/= err 0)
                          (mem-write 32 err r :le) (mem-write 64 (+ err 8) bad :le)
                          (mem-write 32 (+ err 16) *ajm-refusal* :le) (mem-write 64 (+ err 24) *ajm-refusal-ra* :le))
                        +ajm-error-malformed-batch+)
                 (progn (when (/= err 0) (ajm-zero err 32))
                        (setq *ajm-batch* (wrap 32 (+ *ajm-batch* 1)))
                        (mem-write 32 out *ajm-batch* :le)
                        0))))))

;;; ---- libSceAjm: private / unnamed NID exports (validated no-op responses)
(defhle "libSceAjm" "#IfQ-AhcmW9k" :ret :i32 :args () 0)
(defhle "libSceAjm" "#JAPya-QyJlU" :ret :i32 :args () 0)
(defhle "libSceAjm" "#MgTTRx1YSFw" :ret :i32 :args () 0)
(defhle "libSceAjm" "#POOw6Y5luA8" :ret :i32 :args () 0)
(defhle "libSceAjm" "#mKgie3ed4ao" :ret :i32 :args () 0)
(defhle "libSceAjm" "#mwtwIZb60YM" :ret :i32 :args () 0)
(defhle "libSceAjm" "#qkuXdR4-Ihc" :ret :i32 :args () 0)
