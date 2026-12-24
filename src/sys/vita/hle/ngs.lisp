;;;; ngs.lisp - SceNgs, the voice synthesizer: racks of voices, their modules' parameters, patches, the update.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [VITAHEADERS psp2/ngs.h; SCARLETNX src/vita/hle/ngs.c, which models
;;;; Vita3K's ngs/ and its HE-ADPCM decoder (vgmstream's HEVAG)] The system,
;;;; its racks and their voices live in the memory the game gives them: a
;;;; voice's handle is the address of its part of its rack's buffer (#x400
;;;; bytes, #x700 for a Template1 voice: its modules' parameters, #x60 bytes
;;;; each from #x40, which sceNgsVoiceLockParams hands the game, and its
;;;; patches' handles); a voice definition is an address in the kernel's data
;;;; that the game only hands back. Each sceNgsSystemUpdate runs a granule
;;;; (the system's granularity, 64 to 512 frames at its rate): every playing
;;;; simple voice and Template1 player reads its buffers (16-bit PCM or
;;;; HE-ADPCM), linearly resampled to the system's rate (its playback
;;;; frequency times its pitch scalar over the rate), and adds them through its
;;;; patches' 2 x 2 volume matrices to the voices they lead to; a master
;;;; buss's output (module 1's state data) is then the sum as 16-bit stereo,
;;;; which the game sends to its audio port (audio.lisp). The other busses
;;;; (reverb, compressor, mixer, equaliser, distortion, SAS emulation) pass
;;;; their input on unchanged. A player's buffers loop and chain as their loop
;;;; counts and next indices say; with a module callback the player stops at
;;;; each buffer's end and the callback (SceNgsCallbackInfo: the voice, the
;;;; rack, the module ID, the reason, a second word, a pointer, the user data)
;;;; runs as guest code (guest.lisp's tail call) before the update goes on.
;;;; A voice is AVAILABLE again once it runs out of buffers. An ATRAC9 voice
;;;; plays nothing yet (no ATRAC9 player: said once).
;;;;
;;;; SceNgsPlayerParams (module 0): its descriptor (ID #x01015CE6, size), from
;;;; 8 four buffers (12 bytes: the data, its bytes, its loops as 16 bits (-1:
;;;; for ever), the next buffer's index), the frequency (f32 at #x38), the
;;;; pitch scalar (#x3C), the start byte (#x48), the channels (#x4C, 1 or 2),
;;;; the type (#x4F: 0 PCM, 1 HE-ADPCM), the start buffer (#x51).

(in-package :sys.vita)

(defconstant +ngs-err+ #x804A0001)
(defconstant +ngs-err-param+ #x804A0002)
(defconstant +ngs-err-patch+ #x804A000E)
(defconstant +ngs-err-paused+ #x804A0010)
(defconstant +ngs-defs+ (+ +kdata-base+ #x520000))     ; the voice definitions, a word apart
(defconstant +ngs-info+ (+ +kdata-base+ #x521000))     ; a player callback's SceNgsCallbackInfo
(defconstant +ngs-racks+ 16)
(defconstant +ngs-voices+ 512)
(defconstant +ngs-gran-max+ 512)
(defconstant +rack-header+ #x40)
(defconstant +voice-params+ #x40)
(defconstant +module-params+ #x60)
(defconstant +player-id+ #x01015CE6)

;; the definitions: kinds
(defconstant +def-master+ 0)
(defconstant +def-simple+ 1)
(defconstant +def-reverb+ 2)
(defconstant +def-template1+ 3)
(defconstant +def-compressor+ 4)
(defconstant +def-sas+ 5)
(defconstant +def-atrac9+ 6)
(defconstant +def-mixer+ 7)
(defconstant +def-eq+ 8)
(defconstant +def-distortion+ 9)

(defun voice-size (kind) (declare (type u32 kind)) (if (= kind +def-template1+) #x700 #x400))
(defun patch-at (kind) (declare (type u32 kind)) (if (= kind +def-template1+) #x640 #x300))
(defun outputs-of (kind) (declare (type u32 kind)) (cond ((= kind +def-master+) 1) ((= kind +def-template1+) 4) (t 2)))
(defun modules-of (kind)
  (declare (type u32 kind))
  (cond ((or (= kind +def-simple+) (= kind +def-atrac9+)) 6) ((= kind +def-template1+) 10) (t 2)))

(declaim (type u32 *ngs-gran* *ngs-rate* *ngs-epoch* *ngs-updating* *ngs-said-atrac9*))
(defparameter *ngs-gran* 0)
(defparameter *ngs-rate* 0)
(defparameter *ngs-epoch* 0)
(defparameter *ngs-updating* 0)
(defparameter *ngs-said-atrac9* 0)
(declaim (type (simple-array u32 (16)) *rk-addr* *rk-count* *rk-channels* *rk-kind* *rk-first*))
(defparameter *rk-addr* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *rk-count* (make-array 16 :element-type 'u32 :initial-element 0))     ; 0: a free row
(defparameter *rk-channels* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *rk-kind* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *rk-first* (make-array 16 :element-type 'u32 :initial-element 0))

(defmacro define-voice-table (type n &rest names)
  `(progn (declaim (type (simple-array ,type (,n)) ,@names))
          ,@(mapcar (lambda (x) `(defparameter ,x (make-array ,n :element-type ',type :initial-element ,(if (eq type 'single-float) 0.0 0))))
                    names)))
;; each voice: its handle, rack, state (1 active), updates, paused, input's epoch, loops so far, HE-ADPCM's
;; decoded frame's next sample and count
(define-voice-table u32 512 *vo-handle* *vo-rack* *vo-state* *vo-updates* *vo-paused* *vo-epoch* *vo-loops*
  *vo-dec-at* *vo-dec-n*)
(define-voice-table u32 5120 *vo-cb* *vo-cbdata*)              ; 10 modules a voice
(define-voice-table u32 3072 *vo-player*)                       ; 6 SceNgsPlayerStates words a voice
(define-voice-table single-float 512 *vo-phase*)
(define-voice-table single-float 2048 *vo-last*)                ; the last two frames: last L R, next L R
(define-voice-table (signed-byte 32) 4096 *vo-hist*)            ; HE-ADPCM: 2 channels x 4 samples
(define-voice-table (signed-byte 32) 28672 *vo-dec*)            ; HE-ADPCM: 28 frames x 2 channels
;; the patches: 16 a voice (4 outputs x 4), each used, its destination, its destination's input, its matrix
(define-voice-table u32 8192 *pa-used* *pa-dest* *pa-input*)
(define-voice-table single-float 32768 *pa-m*)
;; each voice's input this granule (512 frames x 2), and a master buss's output (16-bit stereo, as words)
(define-voice-table single-float 524288 *vo-in*)
(define-voice-table single-float 1024 *ngs-sound*)
(define-voice-table u32 16384 *ms-out*)                         ; 16 racks' first master voice: 1024 halves each

;; the update's place: the kind's order, the rack, the voice, the frame; a voice started; the callback's
(declaim (type u32 *up-order* *up-rack* *up-voice* *up-frame* *up-started* *up-cb-end* *up-cb-reason* *up-ret*))
(defparameter *up-order* 0)
(defparameter *up-rack* 0)
(defparameter *up-voice* 0)
(defparameter *up-frame* 0)
(defparameter *up-started* 0)
(defparameter *up-cb-end* 0)
(defparameter *up-cb-reason* 0)
(defparameter *up-ret* 0)

(defun def-kind (d)
  "the kind of the voice definition D, or 16"
  (declare (type u32 d))
  (if (and (>= d +ngs-defs+) (= (logand (- d +ngs-defs+) 3) 0) (< (floor (- d +ngs-defs+) 4) 10)) (floor (- d +ngs-defs+) 4) 16))

(defun voice-of (h)
  "the voice row of handle H, or 512"
  (declare (type u32 h))
  (let ((r +ngs-voices+))
    (declare (type u32 r))
    (dotimes (i +ngs-racks+)
      (let ((n (aref *rk-count* i)) (a (aref *rk-addr* i)))
        (when (and (= r +ngs-voices+) (/= n 0) (>= h (+ a +rack-header+)))
          (let* ((off (- h a +rack-header+)) (size (voice-size (aref *rk-kind* i))))
            (when (and (< (floor off size) n) (= (mod off size) 0))
              (setq r (+ (aref *rk-first* i) (floor off size))))))))
    r))

(defun patch-of (h)
  "the patch row (voice x 16 + output x 4 + index) of handle H, or 8192"
  (declare (type u32 h))
  (let ((r 8192))
    (declare (type u32 r))
    (dotimes (i +ngs-racks+)
      (let ((n (aref *rk-count* i)) (a (aref *rk-addr* i)) (k (aref *rk-kind* i)))
        (when (and (= r 8192) (/= n 0) (>= h (+ a +rack-header+)))
          (let* ((off (- h a +rack-header+)) (size (voice-size k)) (idx (floor off size)) (in (mod off size)))
            (when (and (< idx n) (>= in (patch-at k)) (< in (+ (patch-at k) (* 16 (outputs-of k))))
                       (= (logand in 3) 0))
              (setq r (+ (* 16 (+ (aref *rk-first* i) idx)) (floor (- in (patch-at k)) 4))))))))
    r))

(defun voice-kind (v) (declare (type u32 v)) (aref *rk-kind* (aref *vo-rack* v)))
(defun module-params (h m) (declare (type u32 h m)) (+ h +voice-params+ (* m +module-params+)))

(defun clear-input (v)
  (declare (type u32 v))
  (unless (= (aref *vo-epoch* v) *ngs-epoch*)
    (dotimes (i (* 2 *ngs-gran*)) (setf (aref *vo-in* (+ (* v 1024) i)) 0.0))
    (setf (aref *vo-epoch* v) *ngs-epoch*))
  nil)

;;; ---- the system and its racks -------------------------------------------------------------------

(defvhle "sceNgsSystemGetRequiredMemorySize" :ret :u32 :args ((params :u32) (size :addr))
  (if (= size 0) +ngs-err-param+ (progn (mem-write 32 size #x1000 :le) 0)))
;; sceNgsSystemInit(memory, size, SceNgsSystemInitParams* (racks, voices, granularity, rate), handle*)
(defvhle "sceNgsSystemInit" :ret :u32 :args ((memory :u32) (size :u32) (params :addr) (handle :addr))
  (if (or (= memory 0) (= handle 0) (= params 0))
      +ngs-err-param+
      (let ((g (mem-read 32 (+ params 8) :le)) (rate (mem-read 32 (+ params 12) :le)))
        (if (or (= g 0) (/= (mod g 64) 0) (> g +ngs-gran-max+) (= rate 0))
            +ngs-err-param+
            (progn
              (setq *ngs-gran* g *ngs-rate* rate *ngs-epoch* 1 *ngs-updating* 0)
              (dotimes (i +ngs-racks+) (setf (aref *rk-count* i) 0))
              (mem-write 32 handle memory :le)
              (say 2 "ngs: system at " (hex memory 8) ", " (udec g) " frames at " (udec rate) " Hz")
              0)))))
(defvhle "sceNgsSystemRelease" :ret :u32 :args ()
  (if (= *ngs-updating* 1) +ngs-err+ (progn (setq *ngs-gran* 0) (dotimes (i +ngs-racks+) (setf (aref *rk-count* i) 0)) 0)))
(defvhle "sceNgsSystemSetFlags" :ret :u32 :args () 0)

(defvhle "sceNgsRackGetRequiredMemorySize" :ret :u32 :args ((system :u32) (desc :addr) (out :addr))
  (if (or (= desc 0) (= out 0))
      +ngs-err-param+
      (let ((k (def-kind (mem-read 32 desc :le))) (n (mem-read 32 (+ desc 4) :le)))
        (if (or (= k 16) (= n 0) (> n #x10000))
            +ngs-err-param+
            (progn (mem-write 32 out (+ +rack-header+ (* n (voice-size k))) :le) 0)))))

;; sceNgsRackInit(system, SceNgsBufferInfo* (the memory, its size), SceNgsRackDescription* (the definition,
;; the voices, their channels, ...), rack*): its voices from the first free run of rows
(defvhle "sceNgsRackInit" :ret :u32 :args ((system :u32) (buffer :addr) (desc :addr) (out :addr))
  (if (or (= *ngs-gran* 0) (= buffer 0) (= desc 0) (= out 0))
      +ngs-err-param+
      (let* ((addr (mem-read 32 buffer :le)) (size (mem-read 32 (+ buffer 4) :le))
             (k (def-kind (mem-read 32 desc :le))) (n (mem-read 32 (+ desc 4) :le)) (slot 16) (first 0))
        (declare (type u32 slot first))
        (dotimes (i +ngs-racks+)
          (if (= (aref *rk-count* i) 0)
              (when (= slot 16) (setq slot i))
              (setq first (max first (+ (aref *rk-first* i) (aref *rk-count* i))))))
        (cond ((or (= addr 0) (= n 0) (> n +ngs-voices+) (= k 16) (< size (+ +rack-header+ (* n (voice-size k)))))
               +ngs-err-param+)
              ((or (= slot 16) (> (+ first n) +ngs-voices+)) +ngs-err+)
              (t (guest-zero addr (+ +rack-header+ (* n (voice-size k))))
                 (mem-write 32 addr n :le)
                 (setf (aref *rk-addr* slot) addr (aref *rk-count* slot) n (aref *rk-channels* slot) (mem-read 32 (+ desc 8) :le)
                       (aref *rk-kind* slot) k (aref *rk-first* slot) first)
                 (dotimes (i n)
                   (let ((v (+ first i)))
                     (setf (aref *vo-handle* v) (+ addr +rack-header+ (* i (voice-size k))) (aref *vo-rack* v) slot
                           (aref *vo-state* v) 0 (aref *vo-updates* v) 0 (aref *vo-paused* v) 0 (aref *vo-epoch* v) 0)
                     (dotimes (m 10) (setf (aref *vo-cb* (+ (* v 10) m)) 0))
                     (dotimes (q 16) (setf (aref *pa-used* (+ (* v 16) q)) 0))))
                 (mem-write 32 out addr :le)
                 0)))))

(defvhle "sceNgsRackRelease" :ret :u32 :args ((rack :u32))
  (dotimes (i +ngs-racks+) (when (and (/= (aref *rk-count* i) 0) (= (aref *rk-addr* i) rack)) (setf (aref *rk-count* i) 0)))
  0)
(defvhle "sceNgsRackGetVoiceHandle" :ret :u32 :args ((rack :u32) (index :u32) (out :addr))
  (let ((r +ngs-err-param+))
    (declare (type u32 r))
    (dotimes (i +ngs-racks+)
      (when (and (/= (aref *rk-count* i) 0) (= (aref *rk-addr* i) rack) (< index (aref *rk-count* i)) (/= out 0))
        (mem-write 32 out (+ rack +rack-header+ (* index (voice-size (aref *rk-kind* i)))) :le)
        (setq r 0)))
    r))

(defvhle "sceNgsVoiceDefGetMasterBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-master+)))
(defvhle "sceNgsVoiceDefGetSimpleVoice" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-simple+)))
(defvhle "sceNgsVoiceDefGetReverbBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-reverb+)))
(defvhle "sceNgsVoiceDefGetTemplate1" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-template1+)))
(defvhle "sceNgsVoiceDefGetCompressorBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-compressor+)))
(defvhle "sceNgsVoiceDefGetSasEmuVoice" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-sas+)))
(defvhle "sceNgsVoiceDefGetSimpleAtrac9Voice" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-atrac9+)))
(defvhle "sceNgsVoiceDefGetMixerBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-mixer+)))
(defvhle "sceNgsVoiceDefGetEqBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-eq+)))
(defvhle "sceNgsVoiceDefGetDistortionBuss" :ret :u32 :args () (+ +ngs-defs+ (* 4 +def-distortion+)))

;;; ---- parameters --------------------------------------------------------------------------------

;; sceNgsVoiceLockParams(voice, module, struct ID, SceNgsBufferInfo*): the module's room
(defvhle "sceNgsVoiceLockParams" :ret :u32 :args ((h :u32) (m :u32) (id :u32) (out :addr))
  (let ((v (voice-of h)))
    (if (or (= v +ngs-voices+) (= out 0) (>= m (modules-of (voice-kind v))))
        +ngs-err-param+
        (progn (mem-write 32 (module-params h m) id :le)
               (mem-write 32 out (module-params h m) :le)
               (mem-write 32 (+ out 4) +module-params+ :le)
               0))))
(defvhle "sceNgsVoiceUnlockParams" :ret :u32 :args () 0)
(defvhle "sceNgsVoiceSetModuleCallback" :ret :u32 :args ((h :u32) (m :u32) (cb :addr) (data :u32))
  (let ((v (voice-of h)))
    (if (or (= v +ngs-voices+) (>= m (modules-of (voice-kind v))))
        +ngs-err-param+
        (progn (setf (aref *vo-cb* (+ (* v 10) m)) cb (aref *vo-cbdata* (+ (* v 10) m)) data) 0))))
;; sceNgsVoiceSetParamsBlock(voice, block, size, errors*): records of a SceNgsModuleParamHeader (the module,
;; the channel) and the module's parameters (their descriptor: an ID and their size), each into its room
(defvhle "sceNgsVoiceSetParamsBlock" :ret :u32 :args ((h :u32) (block :addr) (size :u32) (errs :addr))
  (let ((v (voice-of h)) (errors 0) (at 0))
    (declare (type u32 errors at))
    (if (or (= v +ngs-voices+) (= block 0))
        +ngs-err-param+
        (progn
          (loop while (<= (+ at 16) size) do
            (let ((m (mem-read 32 (+ block at) :le)) (bytes (mem-read 32 (+ block at 12) :le)))
              (if (or (< bytes 8) (> bytes (- size at 8)))
                  (progn (setq errors (+ errors 1) at size))
                  (progn
                    (if (and (< m (modules-of (voice-kind v))) (<= bytes +module-params+))
                        (guest-move (module-params h m) (+ block at 8) bytes)
                        (setq errors (+ errors 1)))
                    (setq at (+ at 8 bytes))))))
          (unless (= errs 0) (mem-write 32 errs errors :le))
          (if (= errors 0) 0 +ngs-err+)))))
(defvhle "sceNgsVoiceBypassModule" :ret :u32 :args () 0)

;;; ---- voices ------------------------------------------------------------------------------------

(defvhle "sceNgsVoicePlay" :ret :u32 :args ((h :u32))
  (let ((v (voice-of h)))
    (cond ((= v +ngs-voices+) +ngs-err-param+)
          ((/= (aref *vo-state* v) 0) +ngs-err+)
          (t (let ((p (module-params h 0)))
               (setf (aref *vo-state* v) 1 (aref *vo-loops* v) 0 (aref *vo-phase* v) 1.0
                     (aref *vo-dec-at* v) 0 (aref *vo-dec-n* v) 0)
               (dotimes (i 6) (setf (aref *vo-player* (+ (* v 6) i)) 0))
               (setf (aref *vo-player* (* v 6)) (mem-read 32 (+ p #x48) :le)
                     (aref *vo-player* (+ (* v 6) 1)) (wrap 32 (sext 8 (mem-read 8 (+ p #x51)))))
               (dotimes (i 4) (setf (aref *vo-last* (+ (* v 4) i)) 0.0))
               (dotimes (i 8) (setf (aref *vo-hist* (+ (* v 8) i)) 0))
               0)))))
(defvhle "sceNgsVoicePause" :ret :u32 :args ((h :u32))
  (let ((v (voice-of h)))
    (cond ((= v +ngs-voices+) +ngs-err-param+) ((= (aref *vo-paused* v) 1) +ngs-err-paused+)
          (t (setf (aref *vo-paused* v) 1) 0))))
(defvhle "sceNgsVoiceResume" :ret :u32 :args ((h :u32))
  (let ((v (voice-of h))) (if (= v +ngs-voices+) +ngs-err-param+ (progn (setf (aref *vo-paused* v) 0) 0))))
(defvhle "sceNgsVoiceKill" :ret :u32 :args ((h :u32))
  (let ((v (voice-of h)))
    (if (= v +ngs-voices+) +ngs-err-param+ (progn (setf (aref *vo-state* v) 0 (aref *vo-paused* v) 0) 0))))
;; SceNgsVoiceInfo: its state (| #x20 paused), modules, inputs, outputs, patches an output, updates
(defvhle "sceNgsVoiceGetInfo" :ret :u32 :args ((h :u32) (out :addr))
  (let ((v (voice-of h)))
    (if (or (= v +ngs-voices+) (= out 0))
        +ngs-err-param+
        (let ((k (voice-kind v)))
          (mem-write 32 out (logior (aref *vo-state* v) (if (= (aref *vo-paused* v) 1) #x20 0)) :le)
          (mem-write 32 (+ out 4) (modules-of k) :le)
          (mem-write 32 (+ out 8) 1 :le)
          (mem-write 32 (+ out 12) (outputs-of k) :le)
          (mem-write 32 (+ out 16) 4 :le)
          (mem-write 32 (+ out 20) (aref *vo-updates* v) :le)
          0))))
;; sceNgsVoiceGetStateData(voice, module, memory, size): a player's SceNgsPlayerStates; a master buss's
;; output (module 1: the last granule, 16-bit stereo); zeros for the others
(defvhle "sceNgsVoiceGetStateData" :ret :u32 :args ((h :u32) (m :u32) (mem :addr) (size :u32))
  (let ((v (voice-of h)))
    (if (or (= v +ngs-voices+) (= mem 0))
        +ngs-err-param+
        (let ((k (voice-kind v)))
          (guest-zero mem size)
          (cond ((and (or (= k +def-simple+) (= k +def-template1+)) (= m 0))
                 (dotimes (i (min 6 (floor size 4))) (mem-write 32 (+ mem (* 4 i)) (aref *vo-player* (+ (* v 6) i)) :le)))
                ((and (= k +def-master+) (= m 1))
                 (let ((r (aref *vo-rack* v)))
                   (dotimes (i (min (* 2 *ngs-gran*) (floor size 2)))
                     (mem-write 16 (+ mem (* 2 i)) (aref *ms-out* (+ (* r 1024) i)) :le)))))
          0))))

;;; ---- patches -------------------------------------------------------------------------------------

;; sceNgsPatchCreateRouting(SceNgsPatchSetupInfo* (source, output, index (-1: the first free), destination,
;; its input), patch*): the volumes all zero
(defvhle "sceNgsPatchCreateRouting" :ret :u32 :args ((info :addr) (out :addr))
  (if (or (= info 0) (= out 0))
      +ngs-err-param+
      (let* ((src (mem-read 32 info :le)) (o (mem-read 32 (+ info 4) :le)) (idx (mem-read 32 (+ info 8) :le))
             (dst (mem-read 32 (+ info 12) :le)) (v (voice-of src)))
        (cond ((or (= v +ngs-voices+) (= (voice-of dst) +ngs-voices+) (>= o (outputs-of (voice-kind v)))) +ngs-err-param+)
              (t (when (= idx #xFFFFFFFF)
                   (setq idx 4)
                   (dotimes (i 4) (when (and (= idx 4) (= (aref *pa-used* (+ (* v 16) (* o 4) i)) 0)) (setq idx i))))
                 (if (>= idx 4)
                     +ngs-err+
                     (let ((q (+ (* v 16) (* o 4) idx)))
                       (setf (aref *pa-used* q) 1 (aref *pa-dest* q) dst (aref *pa-input* q) (mem-read 32 (+ info 16) :le))
                       (dotimes (i 4) (setf (aref *pa-m* (+ (* q 4) i)) 0.0))
                       (mem-write 32 out (+ src (patch-at (voice-kind v)) (* 4 (+ (* o 4) idx))) :le)
                       0)))))))
(defvhle "sceNgsVoiceGetOutputPatch" :ret :u32 :args ((h :u32) (o :u32) (idx :u32) (out :addr))
  (let ((v (voice-of h)))
    (cond ((or (= v +ngs-voices+) (= out 0) (>= o (outputs-of (voice-kind v))) (>= idx 4)) +ngs-err-param+)
          ((= (aref *pa-used* (+ (* v 16) (* o 4) idx)) 0) (mem-write 32 out 0 :le) +ngs-err-patch+)
          (t (mem-write 32 out (+ h (patch-at (voice-kind v)) (* 4 (+ (* o 4) idx))) :le) 0))))
(defvhle "sceNgsPatchRemoveRouting" :ret :u32 :args ((p :u32))
  (let ((q (patch-of p))) (if (= q 8192) +ngs-err-param+ (progn (setf (aref *pa-used* q) 0) 0))))
;; sceNgsVoicePatchSetVolumesMatrix(patch, SceNgsVolumeMatrix*: [source channel][destination channel])
(defvhle "sceNgsVoicePatchSetVolumesMatrix" :ret :u32 :args ((p :u32) (m :addr))
  (let ((q (patch-of p)))
    (if (or (= q 8192) (= m 0))
        +ngs-err-param+
        (progn (dotimes (i 4) (setf (aref *pa-m* (+ (* q 4) i)) (bits-f32 (mem-read 32 (+ m (* 4 i)) :le)))) 0))))
;; sceNgsPatchGetInfo(patch, SceNgsPatchAudioPropInfo*, SceNgsPatchDeliveryInfo*)
(defvhle "sceNgsPatchGetInfo" :ret :u32 :args ((p :u32) (props :addr) (delivery :addr))
  (let ((q (patch-of p)))
    (if (or (= q 8192) (= (aref *pa-used* q) 0) (= (voice-of (aref *pa-dest* q)) +ngs-voices+))
        +ngs-err-param+
        (let ((v (floor q 16)) (d (voice-of (aref *pa-dest* q))))
          (unless (= props 0)
            (mem-write 32 props (aref *rk-channels* (aref *vo-rack* v)) :le)
            (mem-write 32 (+ props 4) (aref *rk-channels* (aref *vo-rack* d)) :le)
            (dotimes (i 4) (mem-write 32 (+ props 8 (* 4 i)) (f32-bits (aref *pa-m* (+ (* q 4) i))) :le)))
          (unless (= delivery 0)
            (mem-write 32 delivery (aref *vo-handle* v) :le)
            (mem-write 32 (+ delivery 4) (floor (mod q 16) 4) :le)
            (mem-write 32 (+ delivery 8) (mod q 4) :le)
            (mem-write 32 (+ delivery 12) (aref *pa-dest* q) :le)
            (mem-write 32 (+ delivery 16) (aref *pa-input* q) :le))
          0))))

;;; ---- the players -------------------------------------------------------------------------------------

;; HE-ADPCM's [SCARLETNX ngs.c, after vgmstream's HEVAG]: four samples back, and what the code leaves below a whole sample
;; counts. The first five filters are the PlayStation sound chips' (core's row SPU)
(defadpcm he
  (:filters 13
    (0 0 0 0) (7680 0 0 0) (14720 -6656 0 0) (12544 -7040 0 0) (15616 -7680 0 0) (14731 -7059 0 0)
    (14507 -7366 0 0) (13920 -7522 0 0) (13133 -7680 0 0) (12028 -7680 0 0) (10764 -7680 0 0) (9359 -7680 0 0)
    (7832 -7680 0 0) (6201 -7680 0 0) (4488 -7680 0 0) (2717 -7680 0 0) (910 -7680 0 0) (-910 -7680 0 0)
    (-2717 -7680 0 0) (-4488 -7680 0 0) (-6201 -7680 0 0) (-7832 -7680 0 0) (-9359 -7680 0 0)
    (-10764 -7680 0 0) (-12028 -7680 0 0) (-13133 -7680 0 0) (-13920 -7522 0 0) (-14507 -7366 0 0)
    (-14731 -7059 0 0) (5376 -9216 3328 -3072) (-6400 -7168 -3328 -2304) (-10496 -7424 -3584 -1024)
    (-167 -2722 -494 -541) (-7430 -2221 -2298 424) (-8001 -3166 -2814 289) (6018 -4750 2649 -1298)
    (3798 -6946 3875 -1216) (-8237 -2596 -2071 227) (9199 1982 -1382 -2316) (13021 -3044 -3792 1267)
    (13112 -4487 -2250 1665) (-1668 -3744 -6456 840) (7819 -4328 2111 -506) (9571 -1336 -757 487)
    (10032 -2562 300 199) (-4745 -4122 -5486 -1493) (-5896 2378 -4787 -6947) (-1193 -9117 -1237 -3114)
    (2783 -7108 -1575 -1447) (-7334 -2062 -2212 446) (6127 -2577 -315 -18) (9457 -1858 102 258)
    (7876 -4483 2126 -538) (-7172 -1795 -2069 482) (-7358 -2102 -2233 440) (-9170 -3509 -2674 -391)
    (-2638 -2647 -1929 -1637) (1873 9183 1860 -5746) (9214 1859 -1124 -2427) (13204 -3012 -4139 1370)
    (12437 -4792 -256 622) (-2653 -1144 -3182 -6878) (9331 -1048 -828 507) (1642 -620 -946 -4229)
    (4246 -7585 -533 -2259) (-8988 -3891 -2807 44) (-2562 -2735 -1730 -1899) (3182 -483 -714 -1421)
    (7937 -3844 2821 -1019) (10069 -2609 314 195) (8400 -3297 1551 -155) (-8529 -2775 -2432 -336)
    (9477 -1882 108 256) (75 -2241 -298 -6937) (-9143 -4160 -2963 5) (-7270 -1958 -2156 460)
    (-2740 3745 5936 -1089) (8993 1948 -683 -2704) (13101 -2835 -3854 1055) (9543 -1961 130 250)
    (5272 -4270 3124 -3157) (-7696 -3383 -2907 -456) (7309 2523 434 -2461) (10275 -2867 391 172)
    (10940 -3721 665 97) (24 -310 -1262 320) (-8122 -2411 -2311 -271) (-8511 -3067 -2337 163)
    (326 -3846 419 -933) (8895 2194 -541 -2880) (12073 -1876 -2017 -601) (8729 -3423 1674 -169)
    (12950 -3847 -3007 1946) (10038 -2570 302 198) (9385 -2757 1008 41) (-4720 -5006 -2852 -1161)
    (7869 -4326 2135 -501) (2450 -8597 1299 -2780) (10192 -2763 360 181) (11313 -4213 833 53)
    (10154 -2716 345 185) (9638 -1417 -737 482) (3854 -4554 2843 -3397) (6699 -5659 2249 -1074)
    (11082 -3908 728 80) (-1026 -9810 -805 -3462) (10396 -3746 1367 -96) (10287 988 -1915 -1437)
    (7953 3878 -764 -3263) (12689 -3375 -3354 2079) (6641 3166 231 -2089) (-2348 -7354 -1944 -4122)
    (9290 -4039 1885 -246) (4633 -6403 1748 -1619) (11247 -4125 802 61) (9807 -2284 219 222)
    (9736 -1536 -706 473) (8440 -3436 1562 -176) (9307 -1021 -835 509) (1698 -9025 688 -3037)
    (10214 -2791 368 179) (8390 3248 -758 -2989) (7201 3316 46 -2614) (-88 -7809 -538 -4571)
    (6193 -5189 2760 -1245) (12325 -1290 -3284 253) (13064 -4075 -2824 1877) (5333 2999 775 -1132))
  (:range :down :fraction)
  (:sample -2147483648 2147483647))

(defun hevag-decode (v frames channels)
  "voice V's next HE-ADPCM frame (16 bytes a channel at FRAMES): 28 samples a channel. Its filter is in both header bytes
   (one past the 128 means none), and a flag of 7 or more is a frame of silence"
  (declare (type u32 v frames channels))
  (dotimes (c channels)
    (let* ((f (+ frames (* c 16))) (b0 (mem-read 8 f)) (b1 (mem-read 8 (+ f 1)))
           (filter (logior (ash b0 -4) (logand b1 #xF0))) (sound (< (logand b1 15) 7)) (h (+ (* v 8) (* c 4))))
      (with-adpcm (he b0 (if (> filter 127) 0 filter))
          ((aref *vo-hist* h) (aref *vo-hist* (+ h 1)) (aref *vo-hist* (+ h 2)) (aref *vo-hist* (+ h 3)))
        (dotimes (j 28)
          (let* ((b (mem-read 8 (+ f 2 (ash j -1))))
                 (s (if sound (adpcm-next (if (logbitp 0 j) (ash b -4) b)) 0)))
            (declare (type s32 s))
            (setf (aref *vo-dec* (+ (* v 56) (* j channels) c)) (max -32768 (min 32767 s))))))
      (unless sound (dotimes (k 4) (setf (aref *vo-hist* (+ h k)) 0)))))
  (setf (aref *vo-dec-at* v) 0 (aref *vo-dec-n* v) (* 28 channels))
  nil)

;; a player's callback waiting: its reason (0 end of data, 1 swapped buffer, 2 looped buffer), a second word,
;; a pointer
(declaim (type u32 *ev-pending* *ev-reason* *ev-reason2* *ev-pointer*))
(defparameter *ev-pending* 0)
(defparameter *ev-reason* 0)
(defparameter *ev-reason2* 0)
(defparameter *ev-pointer* 0)

(defun player-frame (v params channels adpcm)
  "voice V's next frame into its next L R -> 1, or 0 once it ran out of buffers (or stopped for its
   callback: *EV-PENDING*)"
  (declare (type u32 v params channels adpcm))
  (let ((r 2) (hops 0) (pl (* v 6)))
    (declare (type u32 r hops))
    (loop while (= r 2) do
      (cond
        ((and (= adpcm 1) (< (aref *vo-dec-at* v) (aref *vo-dec-n* v)))
         (let ((at (+ (* v 56) (aref *vo-dec-at* v))))
           (setf (aref *vo-last* (+ (* v 4) 2)) (/ (float (aref *vo-dec* at) 1.0) 32768.0)
                 (aref *vo-last* (+ (* v 4) 3)) (/ (float (aref *vo-dec* (if (> channels 1) (+ at 1) at)) 1.0) 32768.0)
                 (aref *vo-dec-at* v) (+ (aref *vo-dec-at* v) channels))
           (setq r 1)))
        ((>= hops 16) (setq r 0))
        (t
         (setq hops (+ hops 1))
         (let ((cur (aref *vo-player* (+ pl 1))))
           (if (> cur 3)
               (setq r 0)
               (let* ((b (+ params 8 (* cur 12))) (data (mem-read 32 b :le)) (bytes (mem-read 32 (+ b 4) :le))
                      (loops (sext 16 (mem-read 16 (+ b 8) :le))) (next (sext 16 (mem-read 16 (+ b 10) :le)))
                      (at (aref *vo-player* pl)) (unit (if (= adpcm 1) (* 16 channels) (* 2 channels))))
                 (cond
                   ((or (= data 0) (= bytes 0) (logbitp 31 bytes))
                    (setf (aref *vo-player* (+ pl 1)) (wrap 32 next) (aref *vo-player* pl) 0))
                   ((or (>= at bytes) (< (- bytes at) unit))
                    (setf (aref *vo-player* pl) 0)
                    (if (and (/= loops -1) (> (+ (aref *vo-loops* v) 1) loops))
                        (progn
                          (setf (aref *vo-loops* v) 0 (aref *vo-player* (+ pl 1)) (wrap 32 next))
                          (when (/= (aref *vo-cb* (* v 10)) 0)
                            (if (or (< next 0) (> next 3)
                                    (= (mem-read 32 (+ params 8 (* next 12)) :le) 0)
                                    (= (mem-read 32 (+ params 12 (* next 12)) :le) 0))
                                (setq *ev-pending* 1 *ev-reason* 0 *ev-reason2* 0 *ev-pointer* 0)
                                (setq *ev-pending* 1 *ev-reason* 1 *ev-reason2* cur
                                      *ev-pointer* (mem-read 32 (+ params 8 (* next 12)) :le)))
                            (setq r 0)))
                        (progn
                          (setf (aref *vo-loops* v) (+ (aref *vo-loops* v) 1))
                          (when (/= (aref *vo-cb* (* v 10)) 0)
                            (setq *ev-pending* 1 *ev-reason* 2 *ev-reason2* (aref *vo-loops* v) *ev-pointer* data r 0)))))
                   (t
                    (setf (aref *vo-player* pl) (+ at unit)
                          (aref *vo-player* (+ pl 3)) (wrap 32 (+ (aref *vo-player* (+ pl 3)) unit))
                          (aref *vo-player* (+ pl 5)) (wrap 32 (+ (aref *vo-player* (+ pl 5)) unit)))
                    (if (= adpcm 1)
                        (hevag-decode v (+ data at) channels)
                        (let ((l (sext 16 (mem-read 16 (+ data at) :le)))
                              (rr (if (> channels 1) (sext 16 (mem-read 16 (+ data at 2) :le)) (sext 16 (mem-read 16 (+ data at) :le)))))
                          (setf (aref *vo-last* (+ (* v 4) 2)) (/ (float l 1.0) 32768.0)
                                (aref *vo-last* (+ (* v 4) 3)) (/ (float rr 1.0) 32768.0))
                          (setq r 1)))))))))))
    r))

;; a player's granule's result
(defconstant +run-done+ 0)
(defconstant +run-end+ 1)
(defconstant +run-callback+ 2)

(defun player-run (v)
  "voice V's frames from *UP-FRAME* to the granule's end into *NGS-SOUND*, linearly resampled"
  (declare (type u32 v))
  (let* ((params (module-params (aref *vo-handle* v) 0)) (channels (if (= (mem-read 8 (+ params #x4C)) 1) 1 2))
         (type (mem-read 8 (+ params #x4F))) (freq (bits-f32 (mem-read 32 (+ params #x38) :le)))
         (scalar (bits-f32 (mem-read 32 (+ params #x3C) :le)))
         (step (max 0.0 (min 16.0 (* (if (> freq 0.0) (/ freq (float *ngs-rate* 1.0)) 1.0) (if (>= scalar 0.0) scalar 1.0)))))
         (r +run-done+) (o (* v 4)))
    (declare (type u32 r))
    (cond
      ((/= (mem-read 32 params :le) +player-id+) +run-end+)
      ((> type 1) +run-end+)
      (t
       (loop while (and (= r +run-done+) (< *up-frame* *ngs-gran*)) do
         (loop while (and (= r +run-done+) (>= (aref *vo-phase* v) 1.0)) do
           (setf (aref *vo-last* o) (aref *vo-last* (+ o 2)) (aref *vo-last* (+ o 1)) (aref *vo-last* (+ o 3)))
           (setq *ev-pending* 0)
           (if (= (player-frame v params channels type) 1)
               (setf (aref *vo-phase* v) (- (aref *vo-phase* v) 1.0))
               (setq r (if (= *ev-pending* 1) +run-callback+ +run-end+))))
         (when (= r +run-done+)
           (let ((ph (aref *vo-phase* v)))
             (dotimes (c 2)
               (setf (aref *ngs-sound* (+ (* *up-frame* 2) c))
                     (+ (aref *vo-last* (+ o c)) (* (- (aref *vo-last* (+ o 2 c)) (aref *vo-last* (+ o c))) ph)))))
           (setf (aref *vo-phase* v) (+ (aref *vo-phase* v) step))
           (setq *up-frame* (+ *up-frame* 1))))
       r))))

(defun deliver (v)
  "voice V's granule (*NGS-SOUND*) through its patches into the voices they lead to"
  (declare (type u32 v))
  (let ((mono (= (aref *rk-channels* (aref *vo-rack* v)) 1)))
    (dotimes (q (* 4 (outputs-of (voice-kind v))))
      (let ((p (+ (* v 16) q)))
        (when (= (aref *pa-used* p) 1)
          (let ((d (voice-of (aref *pa-dest* p))))
            (when (and (< d +ngs-voices+) (= (aref *vo-state* d) 1) (= (aref *vo-paused* d) 0))
              (clear-input d)
              (let* ((mono-out (= (aref *rk-channels* (aref *vo-rack* d)) 1))
                     (m00 (aref *pa-m* (* p 4))) (m01 (if mono-out 0.0 (aref *pa-m* (+ (* p 4) 1))))
                     (m10 (if mono 0.0 (aref *pa-m* (+ (* p 4) 2))))
                     (m11 (if (or mono mono-out) 0.0 (aref *pa-m* (+ (* p 4) 3)))))
                (dotimes (k *ngs-gran*)
                  (let ((l (aref *ngs-sound* (* k 2))) (r (aref *ngs-sound* (+ (* k 2) 1))) (at (+ (* d 1024) (* k 2))))
                    (setf (aref *vo-in* at) (max -1.0 (min 1.0 (+ (aref *vo-in* at) (* l m00) (* r m10))))
                          (aref *vo-in* (+ at 1)) (max -1.0 (min 1.0 (+ (aref *vo-in* (+ at 1)) (* l m01) (* r m11))))))))))))))
  nil)

;;; ---- the update ----------------------------------------------------------------------------------------

(defun kind-in-order (i)
  "the definitions' order of an update: the sources before the busses they lead to, the master last"
  (declare (type u32 i))
  (case i (0 +def-simple+) (1 +def-atrac9+) (2 +def-template1+) (3 +def-reverb+) (4 +def-mixer+) (5 +def-eq+)
    (6 +def-distortion+) (7 +def-compressor+) (8 +def-sas+) (t +def-master+)))

(defun ngs-callback (v)
  "voice V's player callback, as the update's tail: SceNgsCallbackInfo, then the update goes on"
  (declare (type u32 v))
  (let ((info +ngs-info+))
    (mem-write 32 info (aref *vo-handle* v) :le)
    (mem-write 32 (+ info 4) (aref *rk-addr* (aref *vo-rack* v)) :le)
    (mem-write 32 (+ info 8) #x5CE6 :le)
    (mem-write 32 (+ info 12) *ev-reason* :le)
    (mem-write 32 (+ info 16) *ev-reason2* :le)
    (mem-write 32 (+ info 20) *ev-pointer* :le)
    (mem-write 32 (+ info 24) (aref *vo-cbdata* (* v 10)) :le)
    (setq *up-cb-reason* *ev-reason*)
    (if (= (hle-tail-call (aref *vo-cb* (* v 10)) *up-ret* +cont-ngs+ 0 0 info 0 0 0) 1)
        0
        (progn (setq *ngs-updating* 0) +ngs-err+))))

(defun ngs-continue ()
  "the update from where it is -> 0 when done (or a callback was called: the pc set)"
  (let ((r 0) (go 1))
    (declare (type u32 r go))
    (loop while (and (= go 1) (< *up-order* 10)) do
      (cond
        ((= *up-rack* +ngs-racks+) (setq *up-order* (+ *up-order* 1) *up-rack* 0 *up-voice* 0))
        ((or (= (aref *rk-count* *up-rack*) 0) (/= (aref *rk-kind* *up-rack*) (kind-in-order *up-order*))
             (= *up-voice* (aref *rk-count* *up-rack*)))
         (setq *up-rack* (+ *up-rack* 1) *up-voice* 0))
        (t
         (let* ((v (+ (aref *rk-first* *up-rack*) *up-voice*)) (k (aref *rk-kind* *up-rack*)) (skip 0))
           (declare (type u32 skip))
           (when (= *up-started* 0)
             (if (or (/= (aref *vo-state* v) 1) (= (aref *vo-paused* v) 1))
                 (setq skip 1 *up-voice* (+ *up-voice* 1))
                 (progn
                   (setq *up-started* 1 *up-frame* 0)
                   (clear-input v)
                   (dotimes (i (* 2 *ngs-gran*)) (setf (aref *ngs-sound* i) 0.0))
                   (setf (aref *vo-updates* v) (wrap 32 (+ (aref *vo-updates* v) 1))))))
           (when (= skip 0)
             (cond
               ((= k +def-master+)
                (when (= *up-voice* 0)
                  (dotimes (i (* 2 *ngs-gran*))
                    (setf (aref *ms-out* (+ (* *up-rack* 1024) i))
                          (wrap 16 (max -32768 (min 32767 (floor (* (aref *vo-in* (+ (* v 1024) i)) 32768.0))))))))
                (setq *up-started* 0 *up-voice* (+ *up-voice* 1)))
               (t
                (let ((playing 1))
                  (declare (type u32 playing))
                  (cond
                    ((= k +def-atrac9+)
                     (when (= *ngs-said-atrac9* 0)
                       (setq *ngs-said-atrac9* 1)
                       (say 0 "ngs: an ATRAC9 voice plays nothing (no ATRAC9 player yet)"))
                     (setq playing 0))
                    ((or (= k +def-simple+) (= k +def-template1+))
                     (let ((res (player-run v)))
                       (if (= res +run-callback+)
                           (setq go 0 r (ngs-callback v))
                           (let* ((params (module-params (aref *vo-handle* v) 0))
                                  (ch (if (= (mem-read 8 (+ params #x4C)) 1) 1 2)))
                             (setq playing (if (= res +run-done+) 1 0))
                             (setf (aref *vo-player* (+ (* v 6) 2)) (wrap 32 (+ (aref *vo-player* (+ (* v 6) 2)) (* *ngs-gran* ch)))
                                   (aref *vo-player* (+ (* v 6) 4)) (wrap 32 (+ (aref *vo-player* (+ (* v 6) 4)) (* *ngs-gran* ch))))
                             (when (= *up-cb-end* 1) (setq playing 0 *up-cb-end* 0))))))
                    (t (dotimes (i (* 2 *ngs-gran*)) (setf (aref *ngs-sound* i) (aref *vo-in* (+ (* v 1024) i))))))
                  (when (= go 1)
                    (deliver v)
                    (when (= playing 0) (setf (aref *vo-state* v) 0))
                    (setq *up-started* 0 *up-voice* (+ *up-voice* 1)))))))))))
    (when (= go 1) (setq *ngs-updating* 0))
    r))

(defun ngs-callback-returned (ret)
  "a player's callback returned: its end of data ends the voice's granule; the update goes on"
  (declare (type u32 ret) (ignorable ret))
  (if (= *ngs-updating* 0)
      +ngs-err+
      (progn (when (= *up-cb-reason* 0) (setq *up-cb-end* 1 *up-frame* *ngs-gran*))
             (ngs-continue))))

;; sceNgsSystemUpdate(system): a granule of every voice playing
(defvhle "sceNgsSystemUpdate" :ret :u32 :args ((system :u32))
  (if (or (= *ngs-gran* 0) (= *ngs-updating* 1))
      +ngs-err-param+
      (progn
        (setq *ngs-epoch* (wrap 32 (+ *ngs-epoch* 1)))
        (when (= *ngs-epoch* 0) (dotimes (i +ngs-voices+) (setf (aref *vo-epoch* i) 0)) (setq *ngs-epoch* 1))
        (setq *ngs-updating* 1 *up-order* 0 *up-rack* 0 *up-voice* 0 *up-frame* 0 *up-started* 0 *up-cb-end* 0
              *up-ret* (gr 14))
        (ngs-continue))))
