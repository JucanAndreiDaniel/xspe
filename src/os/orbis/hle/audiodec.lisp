;;;; audiodec.lisp - libSceAudiodec: the CPU audio decoders (ATRAC9, MP3, AAC), decoding silence.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As Ajm (ajm.lisp) the library decodes no audio: a decoder is made,
;;;; told about its stream and gives a frame of silence per call, so a
;;;; game's audio path runs without sound. The structures, checks, sizes
;;;; and error codes are KytyPS5's src/libs/libAudio.cpp (LibAudiodec)
;;;; [KYTYPS5], with AnyPS5's core/libs/prx/libSceAudiodec [ANYPS5]:
;;;;
;;;;   Ctrl      {void *param, void *bsi-info, AuInfo *au, PcmItem *pcm}     (32 bytes)
;;;;   AuInfo    {u32 size 24, void *au #x8, u32 au-size #x10}
;;;;   PcmItem   {u32 size 24, void *pcm #x8, u32 pcm-size #x10}
;;;;   ParamAt9  {u32 size 12, s32 word #x4, u8 config[4] #x8}
;;;;   At9Info   {u32 size 36, channels #x4, bit rate #x8, rate #xC, superframe size #x10,
;;;;              frames in it #x14, next frame size #x18, frame samples #x1C, s32 result #x20}
;;;;   ParamMp3  {u32 size 8, s32 word #x4}
;;;;   Mp3Info   {u32 size 20, header #x4, u8 crc #x8, mode #x9, ext, copyright, original,
;;;;              emphasis, 2 reserved, s32 result #x10}
;;;;   ParamM4aac {u32 size 24 (28 with the non-delay switch), s32 word #x4, config number #x8,
;;;;              sampling frequency index #xC, max channels #x10, HE-AAC #x14}
;;;;   M4aacInfo {u32 size 20, rate #x4, channels #x8, HE-AAC #xC, s32 result #x10}
;;;;
;;;; Codec types 1 ATRAC9, 2 MP3, 3 AAC; word sizes 0 (24 bits in 4 bytes),
;;;; 1 (16 bits), 2 (float). 64 decoders; handles 1..64. A decoder is made
;;;; only after its type's library is initialized (counted per type).
;;;; ATRAC9 frames are 256 samples of up to 2048 bytes, MP3 1152 of up to
;;;; 1441; a decode takes one frame's bytes (or what is left) and gives
;;;; that frame's samples of silence (or what fits). AAC: [KYTYPS5] decodes
;;;; it with a real decoder; here it is silence too, 1024 samples a frame,
;;;; the whole access unit taken, its rate from the sampling frequency
;;;; index (ISO/IEC 14496-3's table) and its channels the maximum (2 when
;;;; 0, at most 8): approximate. ATRAC9 and MP3 read as stereo, 48 kHz.

(in-package :os.orbis)

(defconstant +adec-error-api-fail+ #x807F0000)
(defconstant +adec-error-invalid-type+ #x807F0001)
(defconstant +adec-error-arg+ #x807F0002)
(defconstant +adec-error-invalid-param-size+ #x807F0004)
(defconstant +adec-error-invalid-bsi-info-size+ #x807F0005)
(defconstant +adec-error-invalid-au-info-size+ #x807F0006)
(defconstant +adec-error-invalid-pcm-item-size+ #x807F0007)
(defconstant +adec-error-invalid-ctrl-pointer+ #x807F0008)
(defconstant +adec-error-invalid-param-pointer+ #x807F0009)
(defconstant +adec-error-invalid-bsi-info-pointer+ #x807F000A)
(defconstant +adec-error-invalid-au-info-pointer+ #x807F000B)
(defconstant +adec-error-invalid-pcm-item-pointer+ #x807F000C)
(defconstant +adec-error-invalid-au-pointer+ #x807F000D)
(defconstant +adec-error-invalid-pcm-pointer+ #x807F000E)
(defconstant +adec-error-invalid-handle+ #x807F000F)
(defconstant +adec-error-invalid-word-length+ #x807F0010)
(defconstant +adec-error-invalid-au-size+ #x807F0011)
(defconstant +adec-error-invalid-pcm-size+ #x807F0012)

(defconstant +adec-decoders+ 64)
(declaim (type (simple-array u32 (4)) *adec-init*)
         (type (simple-array u32 (65)) *adec-type* *adec-word* *adec-chans* *adec-rate* *adec-fbytes* *adec-fsamples*))
(defparameter *adec-init* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *adec-type* (make-array 65 :element-type 'u32 :initial-element 0))     ; 0: free
(defparameter *adec-word* (make-array 65 :element-type 'u32 :initial-element 0))
(defparameter *adec-chans* (make-array 65 :element-type 'u32 :initial-element 0))
(defparameter *adec-rate* (make-array 65 :element-type 'u32 :initial-element 0))
(defparameter *adec-fbytes* (make-array 65 :element-type 'u32 :initial-element 0))   ; 0: all the unit
(defparameter *adec-fsamples* (make-array 65 :element-type 'u32 :initial-element 0))

(defun adec-type-p (type) (declare (type u64 type)) (and (>= type 1) (<= type 3)))
(defun adec-word-bytes (w)
  "a word size's bytes a sample, 0 for none"
  (declare (type u64 w))
  (cond ((= w 0) 4) ((= w 1) 2) ((= w 2) 4) (t 0)))
(defun adec-aac-rate (i)
  "an AAC sampling frequency index's rate"
  (declare (type u64 i))
  (case i (0 96000) (1 88200) (2 64000) (3 48000) (4 44100) (5 32000) (6 24000) (7 22050)
    (8 16000) (9 12000) (10 11025) (11 8000) (12 7350) (otherwise 48000)))

(defun adec-check (ctrl type decode)
  "CTRL's pointers and sizes for codec TYPE (and a decode's unit and PCM item) -> 0 or the error"
  (declare (type u64 ctrl type) (type boolean decode))
  (if (= ctrl 0)
      +adec-error-invalid-ctrl-pointer+
      (let ((param (mem-read 64 ctrl :le)) (info (mem-read 64 (+ ctrl 8) :le))
            (au (mem-read 64 (+ ctrl 16) :le)) (pcm (mem-read 64 (+ ctrl 24) :le)))
        (cond ((= param 0) +adec-error-invalid-param-pointer+)
              ((= info 0) +adec-error-invalid-bsi-info-pointer+)
              ((and decode (= au 0)) +adec-error-invalid-au-info-pointer+)
              ((and decode (= pcm 0)) +adec-error-invalid-pcm-item-pointer+)
              ((and decode (/= (mem-read 32 au :le) 24)) +adec-error-invalid-au-info-size+)
              ((and decode (/= (mem-read 32 pcm :le) 24)) +adec-error-invalid-pcm-item-size+)
              ((and decode (= (mem-read 64 (+ au 8) :le) 0)) +adec-error-invalid-au-pointer+)
              ((and decode (= (mem-read 64 (+ pcm 8) :le) 0)) +adec-error-invalid-pcm-pointer+)
              ((not (adec-type-p type)) +adec-error-invalid-type+)
              ((if (= type 3) (< (mem-read 32 param :le) 24) (/= (mem-read 32 param :le) (if (= type 1) 12 8)))
               +adec-error-invalid-param-size+)
              ((/= (mem-read 32 info :le) (if (= type 1) 36 20)) +adec-error-invalid-bsi-info-size+)
              ((= (adec-word-bytes (mem-read 32 (+ param 4) :le)) 0) +adec-error-invalid-word-length+)
              ((and decode (= (mem-read 32 (+ au 16) :le) 0)) +adec-error-invalid-au-size+)
              ((and decode (= (mem-read 32 (+ pcm 16) :le) 0)) +adec-error-invalid-pcm-size+)
              (t 0)))))

(defun adec-info (ctrl h)
  "decoder H's stream info into CTRL's bsi-info (its size word kept)"
  (declare (type u64 ctrl h))
  (let ((info (mem-read 64 (+ ctrl 8) :le)))
    (case (aref *adec-type* h)
      (1 (mem-write 32 (+ info 4) (aref *adec-chans* h) :le)
         (mem-write 32 (+ info 8) 0 :le)
         (mem-write 32 (+ info 12) (aref *adec-rate* h) :le)
         (mem-write 32 (+ info 16) (aref *adec-fbytes* h) :le)
         (mem-write 32 (+ info 20) 1 :le)
         (mem-write 32 (+ info 24) (aref *adec-fbytes* h) :le)
         (mem-write 32 (+ info 28) (aref *adec-fsamples* h) :le)
         (mem-write 32 (+ info 32) 0 :le))
      (2 (mem-write 32 (+ info 4) 0 :le)
         (mem-write 64 (+ info 8) 0 :le)
         (mem-write 8 (+ info 9) (if (= (aref *adec-chans* h) 1) 3 0))      ; mode 3: one channel
         (mem-write 32 (+ info 16) 0 :le))
      (3 (mem-write 32 (+ info 4) (aref *adec-rate* h) :le)
         (mem-write 32 (+ info 8) (aref *adec-chans* h) :le)
         (mem-write 32 (+ info 12) 0 :le)
         (mem-write 32 (+ info 16) 0 :le))
      (otherwise nil))
    nil))

(defhle "libSceAudiodec" "sceAudiodecInitLibrary" :ret :i32 :args ((type :u32))
  (let ((type (wrap 32 type)))
    (if (adec-type-p type)
        (progn (setf (aref *adec-init* type) (+ (aref *adec-init* type) 1)) 0)
        +adec-error-invalid-type+)))
(defhle "libSceAudiodec" "sceAudiodecTermLibrary" :ret :i32 :args ((type :u32))
  (let ((type (wrap 32 type)))
    (if (adec-type-p type)
        (progn (when (> (aref *adec-init* type) 0) (setf (aref *adec-init* type) (- (aref *adec-init* type) 1))) 0)
        +adec-error-invalid-type+)))

;; (ctrl type) -> the handle (1..64), or the error
(defhle "libSceAudiodec" "sceAudiodecCreateDecoder" :ret :i32 :args ((ctrl :addr) (type :u32))
  (let* ((type (wrap 32 type)) (r (if (adec-type-p type) (adec-check ctrl type nil) +adec-error-invalid-type+)))
    (cond ((/= r 0) r)
          ((= (aref *adec-init* type) 0) +adec-error-arg+)
          (t (let ((h 0) (param (mem-read 64 ctrl :le)))
               (loop for k from 1 below (+ +adec-decoders+ 1)
                     do (when (and (= h 0) (= (aref *adec-type* k) 0)) (setq h k)))
               (if (= h 0)
                   +adec-error-arg+
                   (let ((maxch (mem-read 32 (+ param 16) :le)))
                     (setf (aref *adec-type* h) type (aref *adec-word* h) (mem-read 32 (+ param 4) :le)
                           (aref *adec-chans* h) 2 (aref *adec-rate* h) 48000)
                     (cond ((= type 1) (setf (aref *adec-fbytes* h) 2048 (aref *adec-fsamples* h) 256))
                           ((= type 2) (setf (aref *adec-fbytes* h) 1441 (aref *adec-fsamples* h) 1152))
                           (t (setf (aref *adec-fbytes* h) 0 (aref *adec-fsamples* h) 1024
                                    (aref *adec-chans* h) (if (= maxch 0) 2 (min maxch 8))
                                    (aref *adec-rate* h) (adec-aac-rate (mem-read 32 (+ param 12) :le)))))
                     (adec-info ctrl h)
                     h)))))))

(defun adec-handle (h)
  "a used decoder's handle -> it, or 0"
  (declare (type u64 h))
  (if (and (>= h 1) (<= h +adec-decoders+) (/= (aref *adec-type* h) 0)) h 0))

(defhle "libSceAudiodec" "sceAudiodecDeleteDecoder" :ret :i32 :args ((handle :i32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0)
        +adec-error-invalid-handle+
        (progn (setf (aref *adec-type* h) 0) 0))))

(defun adec-decode-one (h ctrl)
  "decode one frame of silence for decoder H into CTRL -> 0 or error"
  (declare (type u64 h ctrl))
  (let ((r (adec-check ctrl (aref *adec-type* h) t)))
    (if (/= r 0)
        r
        (let* ((au (mem-read 64 (+ ctrl 16) :le)) (pcm (mem-read 64 (+ ctrl 24) :le))
               (want (* (aref *adec-fsamples* h) (aref *adec-chans* h) (adec-word-bytes (aref *adec-word* h))))
               (n (min want (mem-read 32 (+ pcm 16) :le)))
               (fb (aref *adec-fbytes* h))
               (used (if (= fb 0) (mem-read 32 (+ au 16) :le) (min fb (mem-read 32 (+ au 16) :le))))
               (out (mem-read 64 (+ pcm 8) :le)))
          (dotimes (i (floor n 4)) (mem-write 32 (+ out (* 4 i)) 0 :le))
          (dotimes (i (logand n 3)) (mem-write 8 (+ out (logand n (lognot 3)) i) 0))
          (mem-write 32 (+ pcm 16) n :le)
          (mem-write 32 (+ au 16) used :le)
          (adec-info ctrl h)
          0))))

;; (handle ctrl): a frame of silence; the unit's and the PCM item's sizes become the bytes taken
;; and given
(defhle "libSceAudiodec" "sceAudiodecDecode" :ret :i32 :args ((handle :i32) (ctrl :addr))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))

;; (handle ctrl nframes): decode up to NFRAMES frames of silence, accumulating au/pcm byte counts
(defhle "libSceAudiodec" "sceAudiodecDecodeNFrames" :ret :i32 :args ((handle :i32) (ctrl :addr) (nframes :u32))
  (let ((h (adec-handle (wrap 32 handle))) (nf (wrap 32 nframes)))
    (cond ((= h 0) +adec-error-invalid-handle+)
          ((= nf 0) +adec-error-arg+)
          (t (let ((r (adec-check ctrl (aref *adec-type* h) t)))
               (if (/= r 0)
                   r
                   (let* ((au (mem-read 64 (+ ctrl 16) :le)) (pcm (mem-read 64 (+ ctrl 24) :le))
                          (au-rem (mem-read 32 (+ au 16) :le)) (pcm-rem (mem-read 32 (+ pcm 16) :le))
                          (out (mem-read 64 (+ pcm 8) :le))
                          (want (* (aref *adec-fsamples* h) (aref *adec-chans* h) (adec-word-bytes (aref *adec-word* h))))
                          (fb (aref *adec-fbytes* h))
                          (au-used 0) (pcm-done 0) (done 0))
                     (declare (type u64 au-rem pcm-rem out want fb au-used pcm-done done))
                     (loop while (and (< done nf) (> au-rem 0) (> pcm-rem 0))
                           do (let ((u (if (= fb 0) au-rem (min fb au-rem)))
                                    (n (min want pcm-rem)))
                                (dotimes (i (floor n 4)) (mem-write 32 (+ out pcm-done (* 4 i)) 0 :le))
                                (dotimes (i (logand n 3)) (mem-write 8 (+ out pcm-done (logand n (lognot 3)) i) 0))
                                (setq au-used (+ au-used u) au-rem (- au-rem u)
                                      pcm-done (+ pcm-done n) pcm-rem (- pcm-rem n)
                                      done (+ done 1))))
                     (mem-write 32 (+ au 16) au-used :le)
                     (mem-write 32 (+ pcm 16) pcm-done :le)
                     (adec-info ctrl h)
                     0)))))))

;; (handle): a decoder's stream state reset ([KYTYPS5] libAudio.cpp AudiodecClearContext); here it
;; keeps none, so a used handle answers 0
(defhle "libSceAudiodec" "sceAudiodecClearContext" :ret :i32 :args ((handle :i32))
  (if (= (adec-handle (wrap 32 handle)) 0) +adec-error-invalid-handle+ 0))

;;; ---- libSceAudiodec.native: context-based & priority decode extensions ([SHADPS4] [ANYPS5]) -----
(declaim (type u64 *adec-ctx-addr*))
(defparameter *adec-ctx-addr* 0)

(defun adec-create-impl (ctrl type)
  (declare (type u64 ctrl type))
  (let ((r (if (adec-type-p type) (adec-check ctrl type nil) +adec-error-invalid-type+)))
    (cond ((/= r 0) r)
          (t (let ((h 0) (param (mem-read 64 ctrl :le)))
               (loop for k from 1 below (+ +adec-decoders+ 1)
                     do (when (and (= h 0) (= (aref *adec-type* k) 0)) (setq h k)))
               (if (= h 0)
                   +adec-error-arg+
                   (let ((maxch (mem-read 32 (+ param 16) :le)))
                     (setf (aref *adec-type* h) type (aref *adec-word* h) (mem-read 32 (+ param 4) :le)
                           (aref *adec-chans* h) 2 (aref *adec-rate* h) 48000)
                     (cond ((= type 1) (setf (aref *adec-fbytes* h) 2048 (aref *adec-fsamples* h) 256))
                           ((= type 2) (setf (aref *adec-fbytes* h) 1441 (aref *adec-fsamples* h) 1152))
                           (t (setf (aref *adec-fbytes* h) 0 (aref *adec-fsamples* h) 1024
                                    (aref *adec-chans* h) (if (= maxch 0) 2 (min maxch 8))
                                    (aref *adec-rate* h) (adec-aac-rate (mem-read 32 (+ param 12) :le)))))
                     (adec-info ctrl h)
                     h)))))))

(defhle "libSceAudiodec.native" "sceAudiodecInitialize" :ret :i32 :args ((context :addr))
  (if (= context 0) +adec-error-arg+ (progn (mem-write 32 context 1 :le) 0)))
(defhle "libSceAudiodec.native" "sceAudiodecTerminate" :ret :i32 :args ((context :addr))
  (if (= context 0) +adec-error-arg+ (progn (mem-write 32 context 0 :le) 0)))
(defhle "libSceAudiodec.native" "sceAudiodecGetContext" :ret :i32 :args ((out :addr))
  (if (= out 0)
      +adec-error-arg+
      (progn (when (= *adec-ctx-addr* 0) (setq *adec-ctx-addr* (kmem-alloc 64 16)))
             (mem-write 64 out *adec-ctx-addr* :le)
             0)))
(defhle "libSceAudiodec.native" "sceAudiodecRegisterCodec" :ret :i32 :args ((context :addr) (codec-type :u32))
  (let ((ty (wrap 32 codec-type)))
    (if (adec-type-p ty) (progn (setf (aref *adec-init* ty) (+ (aref *adec-init* ty) 1)) 0) +adec-error-invalid-type+)))
(defhle "libSceAudiodec.native" "sceAudiodecUnregisterCodec" :ret :i32 :args ((context :addr) (codec-type :u32))
  (let ((ty (wrap 32 codec-type)))
    (if (adec-type-p ty)
        (progn (when (> (aref *adec-init* ty) 0) (setf (aref *adec-init* ty) (- (aref *adec-init* ty) 1))) 0)
        +adec-error-invalid-type+)))
(defhle "libSceAudiodec.native" "sceAudiodecCreateDecoderEx" :ret :i32 :args ((context :addr) (ctrl :addr) (codec-type :u32))
  (adec-create-impl ctrl (wrap 32 codec-type)))
(defhle "libSceAudiodec.native" "sceAudiodecDeleteDecoderEx" :ret :i32 :args ((context :addr) (handle :u32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (progn (setf (aref *adec-type* h) 0) 0))))
(defhle "libSceAudiodec.native" "sceAudiodecDecode2" :ret :i32 :args ((handle :u32) (ctrl :addr))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecodeEx" :ret :i32 :args ((context :addr) (handle :u32) (ctrl :addr))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecode2Ex" :ret :i32 :args ((context :addr) (handle :u32) (ctrl :addr))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecodeWithPriority" :ret :i32 :args ((handle :u32) (ctrl :addr) (priority :i32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecodeWithPriorityEx" :ret :i32 :args ((context :addr) (handle :u32) (ctrl :addr) (priority :i32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecode2WithPriority" :ret :i32 :args ((handle :u32) (ctrl :addr) (priority :i32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecDecode2WithPriorityEx" :ret :i32 :args ((context :addr) (handle :u32) (ctrl :addr) (priority :i32))
  (let ((h (adec-handle (wrap 32 handle))))
    (if (= h 0) +adec-error-invalid-handle+ (adec-decode-one h ctrl))))
(defhle "libSceAudiodec.native" "sceAudiodecClearContextEx" :ret :i32 :args ((context :addr) (handle :u32))
  (if (= (adec-handle (wrap 32 handle)) 0) +adec-error-invalid-handle+ 0))
(defhle "libSceAudiodec.native" "sceAudiodecGetAjmContext" :ret :i32 :args ((context :addr) (ajmi-context :addr) (ajm-context :addr))
  (when (/= ajmi-context 0) (mem-write 32 ajmi-context 1 :le))
  (when (/= ajm-context 0) (mem-write 32 ajm-context 1 :le))
  0)

;;; ---- libSceAudiodecCpu: CPU-memory audio decoder interface ([SHADPS4] [ANYPS5]) ----------------
;;; Memory block layout (16 bytes used): u32 type, u32 word, u32 chans, u32 fsamples.

(defun adec-cpu-query (ctrl memory type)
  (declare (type u64 ctrl memory type))
  (let ((r (if (adec-type-p type) (adec-check ctrl type nil) +adec-error-invalid-type+)))
    (cond ((/= r 0) r)
          ((= memory 0) +adec-error-arg+)
          (t (mem-write 32 (+ memory 8) 4096 :le) 0))))

(defun adec-cpu-init (ctrl memory type)
  (declare (type u64 ctrl memory type))
  (let ((r (if (adec-type-p type) (adec-check ctrl type nil) +adec-error-invalid-type+)))
    (cond ((/= r 0) r)
          ((or (= memory 0) (= (mem-read 64 memory :le) 0)) +adec-error-arg+)
          (t (let* ((work (mem-read 64 memory :le)) (param (mem-read 64 ctrl :le))
                    (word (mem-read 32 (+ param 4) :le))
                    (fsamples (cond ((= type 1) 256) ((= type 2) 1152) (t 1024))))
               (mem-write 32 work type :le)
               (mem-write 32 (+ work 4) word :le)
               (mem-write 32 (+ work 8) 2 :le)
               (mem-write 32 (+ work 12) fsamples :le)
               0)))))

(defun adec-cpu-decode (ctrl memory type)
  (declare (type u64 ctrl memory type))
  (let ((r (if (adec-type-p type) (adec-check ctrl type t) +adec-error-invalid-type+)))
    (cond ((/= r 0) r)
          ((or (= memory 0) (= (mem-read 64 memory :le) 0)) +adec-error-arg+)
          (t (let* ((work (mem-read 64 memory :le))
                    (word (mem-read 32 (+ work 4) :le))
                    (ch (max 1 (mem-read 32 (+ work 8) :le)))
                    (fs (max 256 (mem-read 32 (+ work 12) :le)))
                    (au (mem-read 64 (+ ctrl 16) :le)) (pcm (mem-read 64 (+ ctrl 24) :le))
                    (want (* fs ch (max 2 (adec-word-bytes word))))
                    (n (min want (mem-read 32 (+ pcm 16) :le)))
                    (used (mem-read 32 (+ au 16) :le))
                    (out (mem-read 64 (+ pcm 8) :le)))
               (dotimes (i (floor n 4)) (mem-write 32 (+ out (* 4 i)) 0 :le))
               (dotimes (i (logand n 3)) (mem-write 8 (+ out (logand n (lognot 3)) i) 0))
               (mem-write 32 (+ pcm 16) n :le)
               (mem-write 32 (+ au 16) used :le)
               0)))))

(defhle "libSceAudiodecCpu" "sceAudiodecCpuQueryMemSize" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-query ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuInitDecoder" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-init ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuDecode" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-decode ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuClearContext" :ret :i32 :args ((memory :addr) (type :u32))
  (if (or (= memory 0) (not (adec-type-p (wrap 32 type)))) +adec-error-arg+ 0))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuInternalQueryMemSize" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-query ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuInternalInitDecoder" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-init ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuInternalDecode" :ret :i32 :args ((ctrl :addr) (memory :addr) (type :u32))
  (adec-cpu-decode ctrl memory (wrap 32 type)))
(defhle "libSceAudiodecCpu" "sceAudiodecCpuInternalClearContext" :ret :i32 :args ((memory :addr) (type :u32))
  (if (or (= memory 0) (not (adec-type-p (wrap 32 type)))) +adec-error-arg+ 0))
