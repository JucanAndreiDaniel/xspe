;;;; ngs2.lisp - libSceNgs2: systems, racks and voices, their parameters and states; renders of silence.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PS4's and the PS5's voice engine. A game makes a system (sceNgs2SystemCreate: its option's
;;;; grain, rate and channels), racks of voices on it (a sampler rack plays waveform blocks; submixer,
;;;; reverb and mastering racks take other voices' ports), drives the voices with parameter lists
;;;; (sceNgs2VoiceControl: setup, waveform blocks, events, ports, matrices, pitch) and renders the
;;;; system a grain at a time into its buffers (sceNgs2SystemRender). There is no mixer here: a
;;;; render writes silence of the grain's size, and a playing sampler voice moves through its blocks
;;;; at its rate times its pitch over the system's rate, so that it ends (or, with the CONTINUE flag
;;;; on its blocks, starves) when a real one would; voices' states follow the events as the sources
;;;; have them. Handles are addresses in the buffer the game gives (a system 256 bytes, its name
;;;; first; a rack 256 bytes and 16 a voice, a voice's handle its 16 bytes); with an allocator (guest
;;;; code, not called here) the buffer is the kernel's.
;;;;
;;;; Facts from [ANYPS5] core/libs/prx/libSceNgs2.native (include/Ngs2Types.hpp: the structures, error
;;;; codes, rack ids, waveform types, events, state flags, parameter ids; src/System.cpp, Rack.cpp,
;;;; Voice.cpp, Render.cpp, Jobs.cpp, Export.cpp: the option defaults and checks, the voice events'
;;;; state changes, the render's checks, the query ids) and [KYTYPS5] src/libs/ngs2.cpp (the block
;;;; passes: max(1, repeats), ~0 for ever). No code taken.

(in-package :os.orbis)

(defconstant +n2-out-address+ #x804A8010)
(defconstant +n2-out-size+ #x804A8011)
(defconstant +n2-option-size+ #x804A8013)
(defconstant +n2-buffer-info+ #x804A8020)
(defconstant +n2-buffer-allocator+ #x804A8023)
(defconstant +n2-waveform-type+ #x804A8050)
(defconstant +n2-sample-rate+ #x804A8051)
(defconstant +n2-num-channels+ #x804A8052)
(defconstant +n2-num-blocks+ #x804A8053)
(defconstant +n2-full-blocks+ #x804A8054)
(defconstant +n2-peak-meter-blocks+ #x804A8092)
(defconstant +n2-system-handle+ #x804A8201)
(defconstant +n2-rack-handle+ #x804A8202)
(defconstant +n2-voice-handle+ #x804A8203)
(defconstant +n2-stream-handle+ #x804A8204)
(defconstant +n2-render-buffer+ #x804A8251)
(defconstant +n2-rack-query-id+ #x804A8304)
(defconstant +n2-voice-index+ #x804A8305)
(defconstant +n2-max-voices+ #x804A8309)
(defconstant +n2-num-render-buffers+ #x804A830B)
(defconstant +n2-max-inputs+ #x804A830D)
(defconstant +n2-grain+ #x804A8310)
(defconstant +n2-max-grain+ #x804A8311)
(defconstant +n2-voice-access+ #x804A8351)
(defconstant +n2-param-id+ #x804A835A)
(defconstant +n2-system-query-id+ #x804A835B)
(defconstant +n2-null-param-list+ #x804A8360)

(defconstant +n2-systems+ 8)
(defconstant +n2-pi+ 3.141592653589793d0)
(defconstant +n2-racks+ 64)
(defconstant +n2-voices+ 4096)
(defconstant +n2-blocks+ 16)             ; blocks kept a voice
(defconstant +n2-levels+ 64)             ; levels kept a matrix, matrices 0 and 1

;; systems: handle (0 free), buffer size, max grain, grain, rate, voice channels, uid, renders, user
(defmacro defn2-table (n type &rest names)
  `(progn (declaim (type (simple-array ,type (,n)) ,@names))
          ,@(loop for s in names collect `(defparameter ,s (make-array ,n :element-type ',type :initial-element 0)))))
(defn2-table 8 u64 *n2s-h* *n2s-size* *n2s-renders* *n2s-user*)
(defn2-table 8 u32 *n2s-maxg* *n2s-grain* *n2s-rate* *n2s-maxch* *n2s-uid*)
;; racks: handle, buffer size, system slot, id, voices, channels, ports, matrices, blocks, first voice,
;; user data, uid, max grain, renders
(defn2-table 64 u64 *n2r-h* *n2r-size* *n2r-user* *n2r-renders*)
(defn2-table 64 u32 *n2r-sys* *n2r-id* *n2r-nv* *n2r-ch* *n2r-ports* *n2r-mats* *n2r-nblk* *n2r-first* *n2r-uid*
             *n2r-maxg* *n2r-works* *n2r-inputs*)
;; voices (by pool index): used, state flags, channels, waveform type and rate, pitch (f32 bits),
;; blocks (count, current, passes of it done, CONTINUE), position in the block, samples decoded,
;; waveform data
(defn2-table 4096 u32 *n2v-used* *n2v-state* *n2v-ch* *n2v-wtype* *n2v-wrate* *n2v-pitch* *n2v-nblk* *n2v-cur*
             *n2v-pass* *n2v-cont* *n2v-mcount0* *n2v-mcount1* *n2v-mute* *n2v-bypass* *n2v-dsp-gain*
             *n2v-reverb-preset*)
(defn2-table 4096 u64 *n2v-decoded* *n2v-data*)
(declaim (type (simple-array double-float (4096)) *n2v-pos*))
(defparameter *n2v-pos* (make-array 4096 :element-type 'double-float :initial-element 0d0))
;; blocks: samples, passes (max(1, repeats); ~0 for ever), user data, data size, data byte offset
(defn2-table 65536 u32 *n2b-samples* *n2b-repeats*)
(defn2-table 65536 u64 *n2b-user* *n2b-size* *n2b-offset*)
;; ports (8 a voice): matrix (s32 bits), volume (f32 bits), delay, destination input and handle
(defn2-table 32768 u32 *n2p-matrix* *n2p-volume* *n2p-delay* *n2p-input*)
(defn2-table 32768 u64 *n2p-dest*)
;; matrices 0 and 1's levels (f32 bits)
(defn2-table 524288 u32 *n2m-level*)
(declaim (type u32 *n2-uid*))
(defparameter *n2-uid* 0)

(defun n2-copy (dst src n)
  (declare (type u64 dst src n))
  (dotimes (i n) (mem-write 8 (+ dst i) (mem-read 8 (+ src i))))
  nil)
(defun n2-zero (p n)
  (declare (type u64 p n))
  (dotimes (i (floor n 8)) (mem-write 64 (+ p (* 8 i)) 0 :le))
  (dotimes (i (mod n 8)) (mem-write 8 (+ p (- n 1 i)) 0))
  nil)

(defun n2-sys (h)
  "system handle H's slot, 8 when none"
  (declare (type u64 h))
  (let ((s +n2-systems+))
    (dotimes (i +n2-systems+) (when (and (/= h 0) (= (aref *n2s-h* i) h)) (setq s i)))
    s))
(defun n2-rack (h)
  (declare (type u64 h))
  (let ((s +n2-racks+))
    (dotimes (i +n2-racks+) (when (and (/= h 0) (= (aref *n2r-h* i) h)) (setq s i)))
    s))
(declaim (type u32 *n2-vrack*))
(defparameter *n2-vrack* 0)
(defun n2-voice (h)
  "voice handle H's pool index (its rack in *n2-vrack*), 4096 when none"
  (declare (type u64 h))
  (let ((v +n2-voices+))
    (dotimes (r +n2-racks+)
      (let ((base (+ (aref *n2r-h* r) #x100)))
        (when (and (/= (aref *n2r-h* r) 0) (>= h base) (< h (+ base (* 16 (aref *n2r-nv* r))))
                   (= (logand (- h base) 15) 0))
          (setq v (+ (aref *n2r-first* r) (ash (- h base) -4)) *n2-vrack* r))))
    v))

;;; ---- options --------------------------------------------------------------------------------------
;;; Ngs2SystemOption (144 bytes): u64 size, name[64] #x8, job scheduler options[4] #x48, flags #x68,
;;; max grain #x6C, grain #x70, rate #x74, voice channels #x78; defaults 512, 256, 48000, 8. Grains:
;;; multiples of 64 to the maximum (2048); the rates 11025, 12000, 22050, 24000, 44100, 48000, 88200,
;;; 96000, 176400, 192000; 1..37 channels. A scheduler's max jobs 2..16384 (#x804A8421).

(defun n2-grain-ok (g max) (declare (type u64 g max)) (and (>= g 64) (<= g max) (= (mod g 64) 0)))
(defun n2-rate-ok (r)
  (declare (type u64 r))
  (or (= r 11025) (= r 12000) (= r 22050) (= r 24000) (= r 44100) (= r 48000) (= r 88200) (= r 96000)
      (= r 176400) (= r 192000)))
(defun n2-check-system-option (o)
  "option O (0: the defaults) -> 0 or its error"
  (declare (type u64 o))
  (cond ((= o 0) 0)
        ((/= (mem-read 64 o :le) 144) +n2-option-size+)
        ((not (n2-grain-ok (mem-read 32 (+ o #x6C) :le) 2048)) +n2-max-grain+)
        ((not (n2-grain-ok (mem-read 32 (+ o #x70) :le) (mem-read 32 (+ o #x6C) :le))) +n2-grain+)
        ((not (n2-rate-ok (mem-read 32 (+ o #x74) :le))) +n2-sample-rate+)
        ((or (< (mem-read 32 (+ o #x78) :le) 1) (> (mem-read 32 (+ o #x78) :le) 37)) +n2-num-channels+)
        (t (let ((r 0))
             (dotimes (i 4)
               (let ((j (mem-read 64 (+ o #x48 (* 8 i)) :le)))
                 (when (and (/= j 0) (or (< (mem-read 32 (+ j #x60) :le) 2) (> (mem-read 32 (+ j #x60) :le) 16384)))
                   (setq r #x804A8421))))
             r))))

(defhle "libSceNgs2" "sceNgs2SystemResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-zero o 144) (mem-write 64 o 144 :le) (mem-write 32 (+ o #x6C) 512 :le)
             (mem-write 32 (+ o #x70) 256 :le) (mem-write 32 (+ o #x74) 48000 :le) (mem-write 32 (+ o #x78) 8 :le)
             0)))
;; Ngs2JobSchedulerOption (112 bytes): size, user data, six handlers, reserved[4] (32, #x20000, 700),
;; workers 4, max jobs 1024. The handlers are the library's own (its host jobs): left 0 here, so a
;; system made with the option runs its jobs itself, as every system here does
(defhle "libSceNgs2" "sceNgs2JobSchedulerResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      #x804A8012
      (progn (n2-zero o 112) (mem-write 64 o 112 :le)
             (mem-write 64 (+ o #x40) 32 :le) (mem-write 64 (+ o #x48) #x20000 :le) (mem-write 64 (+ o #x50) 700 :le)
             (mem-write 32 (+ o #x60) 4 :le) (mem-write 32 (+ o #x64) 1024 :le)
             0)))

;;; ---- systems ------------------------------------------------------------------------------------------
;;; Ngs2ContextBufferInfo (64 bytes): the host buffer, its size, 5 reserved, user data.

(defhle "libSceNgs2" "sceNgs2SystemQueryBufferSize" :ret :i32 :args ((o :addr) (info :addr))
  (if (= info 0)
      +n2-out-address+
      (let ((r (progn (n2-zero info 56) (n2-check-system-option o))))
        (when (= r 0) (mem-write 64 (+ info 8) #x100 :le))
        r)))

(defun n2-system-make (o buf size out)
  (declare (type u64 o buf size out))
  (let ((s (n2-sys 0)))
    (dotimes (i +n2-systems+) (when (and (= s +n2-systems+) (= (aref *n2s-h* i) 0)) (setq s i)))
    (if (= s +n2-systems+)
        +n2-buffer-info+                    ; *unverified*: no more systems
        (progn (setq *n2-uid* (wrap 32 (+ *n2-uid* 1)))
               (n2-zero buf #x100)
               (when (/= o 0) (n2-copy buf (+ o 8) 64))
               (setf (aref *n2s-h* s) buf (aref *n2s-size* s) size (aref *n2s-renders* s) 0 (aref *n2s-user* s) 0
                     (aref *n2s-maxg* s) (if (= o 0) 512 (mem-read 32 (+ o #x6C) :le))
                     (aref *n2s-grain* s) (if (= o 0) 256 (mem-read 32 (+ o #x70) :le))
                     (aref *n2s-rate* s) (if (= o 0) 48000 (mem-read 32 (+ o #x74) :le))
                     (aref *n2s-maxch* s) (if (= o 0) 8 (mem-read 32 (+ o #x78) :le))
                     (aref *n2s-uid* s) *n2-uid*)
               (mem-write 64 out buf :le)
               0))))
(defhle "libSceNgs2" "sceNgs2SystemCreate" :ret :i32 :args ((o :addr) (info :addr) (out :addr))
  (cond ((or (= info 0) (= (mem-read 64 info :le) 0)) +n2-buffer-info+)
        ((= out 0) +n2-out-address+)
        (t (let ((r (n2-check-system-option o)))
             (if (/= r 0) r (n2-system-make o (mem-read 64 info :le) (mem-read 64 (+ info 8) :le) out))))))
;; (option allocator handle): Ngs2BufferAllocator {alloc, free, user data}; the buffer the kernel's
(defhle "libSceNgs2" "sceNgs2SystemCreateWithAllocator" :ret :i32 :args ((o :addr) (alloc :addr) (out :addr))
  (cond ((or (= alloc 0) (= (mem-read 64 alloc :le) 0)) +n2-buffer-allocator+)
        ((= out 0) +n2-out-address+)
        (t (let ((r (n2-check-system-option o)))
             (if (/= r 0) r (n2-system-make o (kmem-alloc #x100 16) #x100 out))))))
(defun n2-rack-free (r)
  (declare (type u32 r))
  (dotimes (k (aref *n2r-nv* r)) (setf (aref *n2v-used* (+ (aref *n2r-first* r) k)) 0))
  (setf (aref *n2r-h* r) 0)
  nil)
(defhle "libSceNgs2" "sceNgs2SystemDestroy" :ret :i32 :args ((h :u64) (info :addr))
  (when (/= info 0) (n2-zero info 64))
  (let ((s (n2-sys h)))
    (if (= s +n2-systems+)
        +n2-system-handle+
        (progn (dotimes (r +n2-racks+)
                 (when (and (/= (aref *n2r-h* r) 0) (= (aref *n2r-sys* r) s)) (n2-rack-free r)))
               (when (/= info 0) (mem-write 64 info h :le) (mem-write 64 (+ info 8) (aref *n2s-size* s) :le))
               (setf (aref *n2s-h* s) 0)
               0))))
(defhle "libSceNgs2" "sceNgs2SystemLock" :ret :i32 :args ((h :u64)) (if (= (n2-sys h) +n2-systems+) +n2-system-handle+ 0))
(defhle "libSceNgs2" "sceNgs2SystemUnlock" :ret :i32 :args ((h :u64)) (if (= (n2-sys h) +n2-systems+) +n2-system-handle+ 0))
(defhle "libSceNgs2" "sceNgs2SystemSetUserData" :ret :u64 :args ((h :u64) (u :u64))
  (let ((s (n2-sys h))) (if (= s +n2-systems+) +n2-system-handle+ (progn (setf (aref *n2s-user* s) u) 0))))
(defhle "libSceNgs2" "sceNgs2SystemGetUserData" :ret :u64 :args ((h :u64) (out :u64))
  (let ((s (n2-sys h)))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((= out 0) +n2-out-address+)
          (t (mem-write 64 out (aref *n2s-user* s) :le) 0))))
(defhle "libSceNgs2" "sceNgs2SystemSetGrainSamples" :ret :i32 :args ((h :u64) (n :u32))
  (let ((s (n2-sys h)))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((not (n2-grain-ok (wrap 32 n) (aref *n2s-maxg* s))) +n2-grain+)
          (t (setf (aref *n2s-grain* s) (wrap 32 n)) 0))))
(defhle "libSceNgs2" "sceNgs2SystemSetSampleRate" :ret :u64 :args ((h :u64) (rate :u64))
  (let ((s (n2-sys h)))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((not (n2-rate-ok (wrap 32 rate))) +n2-sample-rate+)
          (t (setf (aref *n2s-rate* s) (wrap 32 rate)) 0))))
;; Ngs2SystemInfo (184 bytes): name[64], handle #x40, buffer info #x48, uid #x88, min and max grain
;; #x8C, state flags #x94 (1), racks #x98, last render ratio #x9C, tick #xA0, renders #xA8, rate #xB0,
;; grain #xB4
(defun n2-system-info (s info)
  (declare (type u32 s) (type u64 info))
  (let ((h (aref *n2s-h* s)) (n 0))
    (dotimes (r +n2-racks+) (when (and (/= (aref *n2r-h* r) 0) (= (aref *n2r-sys* r) s)) (setq n (+ n 1))))
    (n2-zero info 184)
    (n2-copy info h 64)
    (mem-write 64 (+ info #x40) h :le)
    (mem-write 64 (+ info #x48) h :le) (mem-write 64 (+ info #x50) (aref *n2s-size* s) :le)
    (mem-write 32 (+ info #x88) (aref *n2s-uid* s) :le)
    (mem-write 32 (+ info #x8C) 64 :le) (mem-write 32 (+ info #x90) (aref *n2s-maxg* s) :le)
    (mem-write 32 (+ info #x94) 1 :le) (mem-write 32 (+ info #x98) n :le)
    (mem-write 64 (+ info #xA8) (aref *n2s-renders* s) :le)
    (mem-write 32 (+ info #xB0) (aref *n2s-rate* s) :le) (mem-write 32 (+ info #xB4) (aref *n2s-grain* s) :le)
    0))
(defhle "libSceNgs2" "sceNgs2SystemGetInfo" :ret :i32 :args ((h :u64) (info :addr) (size :usize))
  (let ((s (n2-sys h)))
    (cond ((= info 0) +n2-out-address+)
          ((/= size 184) +n2-out-size+)
          ((= s +n2-systems+) +n2-system-handle+)
          (t (n2-system-info s info)))))
;; (handle id info size): #xF04000 the info, #xF04001 the user data; others refused
(defhle "libSceNgs2" "sceNgs2SystemQueryInfo" :ret :i32 :args ((h :u64) (id :u32) (info :addr) (size :usize))
  (let ((s (n2-sys h)) (q (logand id #xFFFFFF)))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((and (/= q #xF04000) (/= q #xF04001)) +n2-system-query-id+)
          ((= info 0) +n2-out-address+)
          ((< size (if (= q #xF04000) 184 8)) +n2-out-size+)
          ((= q #xF04000) (n2-system-info s info))
          (t (mem-write 64 info (aref *n2s-user* s) :le) 0))))
;; (out max) -> the systems (their count; the first MAX written)
(defhle "libSceNgs2" "sceNgs2SystemEnumHandles" :ret :i32 :args ((out :addr) (max :u32))
  (if (and (/= (wrap 32 max) 0) (= out 0))
      #x804A0053
      (let ((n 0))
        (dotimes (s +n2-systems+)
          (when (/= (aref *n2s-h* s) 0)
            (when (and (/= out 0) (< n (wrap 32 max))) (mem-write 64 (+ out (* 8 n)) (aref *n2s-h* s) :le))
            (setq n (+ n 1))))
        n)))
(defhle "libSceNgs2" "sceNgs2SystemEnumRackHandles" :ret :i32 :args ((h :u64) (out :addr) (max :u32))
  (let ((s (n2-sys h)))
    (cond ((and (/= (wrap 32 max) 0) (= out 0)) #x804A0053)
          ((= s +n2-systems+) #x804A0230)
          (t (let ((n 0))
               (dotimes (r +n2-racks+)
                 (when (and (/= (aref *n2r-h* r) 0) (= (aref *n2r-sys* r) s))
                   (when (and (/= out 0) (< n (wrap 32 max))) (mem-write 64 (+ out (* 8 n)) (aref *n2r-h* r) :le))
                   (setq n (+ n 1))))
               n)))))

;;; ---- racks -----------------------------------------------------------------------------------------
;;; Ngs2RackOption (176 bytes): u64 size, name[64], flags #x48, max grain #x4C, voices #x50, input delay
;;; blocks #x54, matrices #x58, ports #x5C, voice channels #x60, output channels #x64; then by rack: a
;;; sampler (#x1000; 216 bytes) channel works #xB0, codec caches, waveform blocks #xB8 (1..32), ...,
;;; peak meter blocks #xD0 (1..256); a submixer (#x2000; 200) channels #xB0, ..., inputs #xBC, peak
;;; meter blocks #xC0 (1..256); reverb (#x2001) and mastering (#x3000; 184) channels #xB0. Defaults:
;;; grain 512, 1 voice (a sampler 256), 1 matrix, 8 ports (mastering none), 8 channels, 4 blocks.
;;; The custom racks (#x4001 1304 bytes, #x4002 and #x4003 1288) have no defaults ([ANYPS5]: not
;;; known): without an option, refused (INVALID_OPTION_SIZE, *unverified*).

(defun n2-option-size (id)
  (declare (type u64 id))
  (case id (#x1000 216) (#x2000 200) (#x2001 184) (#x3000 184) (#x4001 1304) (#x4002 1288) (#x4003 1288) (otherwise 0)))
(defun n2-check-rack-option (id o)
  (declare (type u64 id o))
  (let ((size (n2-option-size id)))
    (cond ((= size 0) +n2-param-id+)                                       ; *unverified*: an unknown rack
          ((= o 0) (if (>= id #x4000) +n2-option-size+ 0))
          ((/= (mem-read 64 o :le) size) +n2-option-size+)
          ((and (= id #x1000) (or (= (mem-read 32 (+ o #xB8) :le) 0) (> (mem-read 32 (+ o #xB8) :le) 32))) +n2-num-blocks+)
          ((and (= id #x1000) (or (< (mem-read 32 (+ o #xD0) :le) 1) (> (mem-read 32 (+ o #xD0) :le) 256))) +n2-peak-meter-blocks+)
          ((and (= id #x2000) (or (< (mem-read 32 (+ o #xC0) :le) 1) (> (mem-read 32 (+ o #xC0) :le) 256))) +n2-peak-meter-blocks+)
          ((and (>= id #x4002) (= (mem-read 32 (+ o #x508) :le) 0)) +n2-max-inputs+)
          ((and (>= id #x4002) (> (mem-read 32 (+ o #x500) :le) 37)) +n2-num-channels+)
          ((and (= id #x4001) (= (mem-read 32 (+ o #x504) :le) 0)) +n2-num-blocks+)
          ((= (mem-read 32 (+ o #x50) :le) 0) +n2-max-voices+)
          (t 0))))
(defun n2-rack-voices (id o)
  (declare (type u64 id o))
  (if (= o 0) (if (= id #x1000) 256 1) (mem-read 32 (+ o #x50) :le)))

(defhle "libSceNgs2" "sceNgs2RackQueryBufferSize" :ret :i32 :args ((id :u32) (o :addr) (info :addr))
  (if (= info 0)
      +n2-out-address+
      (let ((r (n2-check-rack-option (wrap 32 id) o)))
        (when (= r 0)
          (n2-zero info 56)
          (mem-write 64 (+ info 8) (+ #x100 (* 16 (n2-rack-voices (wrap 32 id) o))) :le))
        r)))

(defun n2-rack-make (sysh id o buf size out)
  (declare (type u64 sysh id o buf size out))
  (let ((s (n2-sys sysh)) (r (n2-rack 0)) (nv (n2-rack-voices id o)) (first +n2-voices+))
    (dotimes (i +n2-racks+) (when (and (= r +n2-racks+) (= (aref *n2r-h* i) 0)) (setq r i)))
    ;; NV free voices in a row
    (let ((run 0))
      (dotimes (v +n2-voices+)
        (when (= first +n2-voices+)
          (if (= (aref *n2v-used* v) 0) (setq run (+ run 1)) (setq run 0))
          (when (= run nv) (setq first (- (+ v 1) nv))))))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((or (= r +n2-racks+) (= first +n2-voices+) (> nv 4096)) +n2-max-voices+)     ; *unverified*: out of room
          (t (setq *n2-uid* (wrap 32 (+ *n2-uid* 1)))
             (n2-zero buf (+ #x100 (* 16 nv)))
             (when (/= o 0) (n2-copy buf (+ o 8) 64))
             (setf (aref *n2r-h* r) buf (aref *n2r-size* r) size (aref *n2r-sys* r) s (aref *n2r-id* r) id
                   (aref *n2r-nv* r) nv (aref *n2r-first* r) first (aref *n2r-user* r) 0 (aref *n2r-uid* r) *n2-uid*
                   (aref *n2r-renders* r) 0
                   (aref *n2r-ch* r) (cond ((= o 0) (if (= id #x1000) 8 8))
                                           ((or (= id #x2000) (= id #x2001) (= id #x3000)) (mem-read 32 (+ o #xB0) :le))
                                           ((>= id #x4002) (mem-read 32 (+ o #x500) :le))
                                           (t 8))
                   (aref *n2r-ports* r) (cond ((= o 0) (if (= id #x3000) 0 8)) (t (min 8 (mem-read 32 (+ o #x5C) :le))))
                   (aref *n2r-mats* r) (cond ((= o 0) (if (= id #x3000) 0 1)) (t (mem-read 32 (+ o #x58) :le)))
                   (aref *n2r-maxg* r) (if (= o 0) 512 (mem-read 32 (+ o #x4C) :le))
                   (aref *n2r-works* r) (if (and (= id #x1000) (/= o 0)) (mem-read 32 (+ o #xB0) :le) (if (= id #x1000) 256 0))
                   (aref *n2r-inputs* r) (cond ((and (= id #x2000) (/= o 0)) (mem-read 32 (+ o #xBC) :le))
                                               ((and (>= id #x4002) (/= o 0)) (mem-read 32 (+ o #x508) :le))
                                               ((= id #x2000) 1) (t 0))
                   (aref *n2r-nblk* r) (cond ((= o 0) 4) ((= id #x1000) (mem-read 32 (+ o #xB8) :le))
                                             ((= id #x4001) (min 32 (mem-read 32 (+ o #x504) :le))) (t 0)))
             (dotimes (k nv) (n2-voice-reset (+ first k) 1))
             (mem-write 64 out buf :le)
             0))))
(defhle "libSceNgs2" "sceNgs2RackCreate" :ret :i32 :args ((sysh :u64) (id :u32) (o :addr) (info :addr) (out :addr))
  (cond ((or (= info 0) (= (mem-read 64 info :le) 0)) +n2-buffer-info+)
        ((= out 0) +n2-out-address+)
        (t (let ((r (n2-check-rack-option (wrap 32 id) o)))
             (if (/= r 0) r (n2-rack-make sysh (wrap 32 id) o (mem-read 64 info :le) (mem-read 64 (+ info 8) :le) out))))))
(defhle "libSceNgs2" "sceNgs2RackCreateWithAllocator" :ret :i32 :args ((sysh :u64) (id :u32) (o :addr) (alloc :addr) (out :addr))
  (cond ((or (= alloc 0) (= (mem-read 64 alloc :le) 0)) +n2-buffer-allocator+)
        ((= out 0) +n2-out-address+)
        (t (let ((r (n2-check-rack-option (wrap 32 id) o)))
             (if (/= r 0)
                 r
                 (let ((size (+ #x100 (* 16 (n2-rack-voices (wrap 32 id) o)))))
                   (n2-rack-make sysh (wrap 32 id) o (kmem-alloc size 16) size out)))))))
(defhle "libSceNgs2" "sceNgs2RackDestroy" :ret :i32 :args ((h :u64) (info :addr))
  (when (/= info 0) (n2-zero info 64))
  (let ((r (n2-rack h)))
    (if (= r +n2-racks+)
        +n2-rack-handle+
        (progn (when (/= info 0) (mem-write 64 info h :le) (mem-write 64 (+ info 8) (aref *n2r-size* r) :le))
               (n2-rack-free r)
               0))))
(defhle "libSceNgs2" "sceNgs2RackLock" :ret :i32 :args ((h :u64)) (if (= (n2-rack h) +n2-racks+) +n2-rack-handle+ 0))
(defhle "libSceNgs2" "sceNgs2RackUnlock" :ret :i32 :args ((h :u64)) (if (= (n2-rack h) +n2-racks+) +n2-rack-handle+ 0))
(defhle "libSceNgs2" "sceNgs2RackSetUserData" :ret :u64 :args ((h :u64) (u :u64))
  (let ((r (n2-rack h))) (if (= r +n2-racks+) +n2-rack-handle+ (progn (setf (aref *n2r-user* r) u) 0))))
(defhle "libSceNgs2" "sceNgs2RackGetUserData" :ret :u64 :args ((h :u64) (out :u64))
  (let ((r (n2-rack h)))
    (cond ((= r +n2-racks+) +n2-rack-handle+)
          ((= out 0) +n2-out-address+)
          (t (mem-write 64 out (aref *n2r-user* r) :le) 0))))
(defhle "libSceNgs2" "sceNgs2RackGetVoiceHandle" :ret :i32 :args ((h :u64) (i :u32) (out :addr))
  (let ((r (n2-rack h)))
    (cond ((= r +n2-racks+) +n2-rack-handle+)
          ((= out 0) +n2-out-address+)
          ((>= (wrap 32 i) (aref *n2r-nv* r)) +n2-voice-index+)
          (t (mem-write 64 out (+ h #x100 (* 16 (wrap 32 i))) :le) 0))))
;; Ngs2RackInfo (232 bytes): name[64], handle #x40, buffer info #x48, system #x88, type #x90 (0
;; sampler, 1 submixer or reverb, 2 mastering), id #x94, uid #x98, min and max grain #x9C, voices
;; #xA4, channel works #xA8, inputs #xAC, matrices #xB0, ports #xB4, voice and output channels #xB8,
;; modules, buffers, state flags #xC8, ratio, tick, renders #xD8, active voices #xE0, works
(defun n2-rack-info (r info)
  (declare (type u32 r) (type u64 info))
  (let ((h (aref *n2r-h* r)) (id (aref *n2r-id* r)) (active 0))
    (dotimes (k (aref *n2r-nv* r))
      (when (/= (logand (aref *n2v-state* (+ (aref *n2r-first* r) k)) 1) 0) (setq active (+ active 1))))
    (n2-zero info 232)
    (n2-copy info h 64)
    (mem-write 64 (+ info #x40) h :le)
    (mem-write 64 (+ info #x48) h :le) (mem-write 64 (+ info #x50) (aref *n2r-size* r) :le)
    (mem-write 64 (+ info #x88) (aref *n2s-h* (aref *n2r-sys* r)) :le)
    (mem-write 32 (+ info #x90) (cond ((or (= id #x1000) (= id #x4001)) 0) ((or (= id #x3000) (= id #x4003)) 2) (t 1)) :le)
    (mem-write 32 (+ info #x94) id :le) (mem-write 32 (+ info #x98) (aref *n2r-uid* r) :le)
    (mem-write 32 (+ info #x9C) 64 :le) (mem-write 32 (+ info #xA0) (aref *n2r-maxg* r) :le)
    (mem-write 32 (+ info #xA4) (aref *n2r-nv* r) :le) (mem-write 32 (+ info #xA8) (aref *n2r-works* r) :le)
    (mem-write 32 (+ info #xAC) (aref *n2r-inputs* r) :le) (mem-write 32 (+ info #xB0) (aref *n2r-mats* r) :le)
    (mem-write 32 (+ info #xB4) (aref *n2r-ports* r) :le) (mem-write 32 (+ info #xB8) (aref *n2r-ch* r) :le)
    (mem-write 32 (+ info #xBC) (aref *n2r-ch* r) :le) (mem-write 32 (+ info #xC8) 1 :le)
    (mem-write 64 (+ info #xD8) (aref *n2r-renders* r) :le) (mem-write 32 (+ info #xE0) active :le)
    0))
(defhle "libSceNgs2" "sceNgs2RackGetInfo" :ret :u64 :args ((h :u64) (info :u64) (size :u64))
  (let ((r (n2-rack h)))
    (cond ((= r +n2-racks+) +n2-rack-handle+)
          ((= info 0) +n2-out-address+)
          ((< size 232) +n2-out-size+)
          (t (n2-rack-info r info)))))
;; (handle id info size): #xF14000 the info, #xF14001 the user data
(defhle "libSceNgs2" "sceNgs2RackQueryInfo" :ret :i32 :args ((h :u64) (id :u32) (info :addr) (size :usize))
  (let ((r (n2-rack h)) (q (logand id #xFFFFFF)))
    (cond ((= r +n2-racks+) +n2-rack-handle+)
          ((and (/= q #xF14000) (/= q #xF14001)) +n2-rack-query-id+)
          ((= info 0) +n2-out-address+)
          ((< size (if (= q #xF14000) 232 8)) +n2-out-size+)
          ((= q #xF14000) (n2-rack-info r info))
          (t (mem-write 64 info (aref *n2r-user* r) :le) 0))))
(defhle "libSceNgs2" "sceNgs2RackReset" :ret :i32 :args ((h :u64))
  (let ((r (n2-rack h)))
    (if (= r +n2-racks+)
        +n2-rack-handle+
        (progn (dotimes (k (aref *n2r-nv* r)) (n2-voice-reset (+ (aref *n2r-first* r) k) 1))
               (setf (aref *n2r-renders* r) 0)
               0))))
(defun n2-reset-rack-base (o size voices mats ports ch)
  (declare (type u64 o size voices mats ports ch))
  (n2-zero o size)
  (mem-write 64 o size :le)
  (mem-write 32 (+ o #x4C) 512 :le)
  (mem-write 32 (+ o #x50) voices :le)
  (mem-write 32 (+ o #x58) mats :le)
  (mem-write 32 (+ o #x5C) ports :le)
  (mem-write 32 (+ o #x60) ch :le)
  (mem-write 32 (+ o #x64) ch :le)
  nil)
(defhle "libSceNgs2" "sceNgs2SamplerRackResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-reset-rack-base o 216 256 1 8 8)
             (mem-write 32 (+ o #xB0) 256 :le)
             (mem-write 32 (+ o #xB8) 4 :le)
             (mem-write 32 (+ o #xD0) 1 :le)
             0)))
(defhle "libSceNgs2" "sceNgs2SubmixerRackResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-reset-rack-base o 200 1 1 8 8)
             (mem-write 32 (+ o #xB0) 8 :le)
             (mem-write 32 (+ o #xBC) 1 :le)
             (mem-write 32 (+ o #xC0) 1 :le)
             0)))
(defhle "libSceNgs2" "sceNgs2ReverbRackResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-reset-rack-base o 184 1 1 8 8)
             (mem-write 32 (+ o #xB0) 8 :le)
             0)))
(defhle "libSceNgs2" "sceNgs2MasteringRackResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-reset-rack-base o 184 1 0 0 8)
             (mem-write 32 (+ o #xB0) 8 :le)
             0)))
(defhle "libSceNgs2" "sceNgs2CustomRackResetOption" :ret :i32 :args ((id :u32) (o :addr))
  (let ((sz (n2-option-size (wrap 32 id))))
    (cond ((= o 0) +n2-out-address+)
          ((= sz 0) +n2-param-id+)
          (t (n2-reset-rack-base o sz 1 1 8 8)
             (when (= (wrap 32 id) #x4001) (mem-write 32 (+ o #x504) 4 :le))
             (when (>= (wrap 32 id) #x4002)
               (mem-write 32 (+ o #x500) 8 :le)
               (mem-write 32 (+ o #x508) 1 :le))
             0))))

;;; ---- voices -------------------------------------------------------------------------------------------
;;; Events: PLAY 1, STOP 2, STOP_IMM 4, KILL 8, PAUSE 16, RESUME 32. State flags: INUSE 1, PLAYING 2,
;;; PAUSED 4, STOPPED 8, EMPTY #x20; the states: empty 0, playing 3, paused 5, stopped (its release)
;;; 11, which the next render empties. A playing sampler at the end of its blocks empties, or with
;;; the CONTINUE flag (1) on its last blocks starves: playing, EMPTY set.

(defun n2-voice-reset (v ports)
  "voice V emptied; with PORTS its ports and matrices too (a setup)"
  (declare (type u32 v ports))
  (setf (aref *n2v-used* v) 1 (aref *n2v-state* v) 0 (aref *n2v-nblk* v) 0 (aref *n2v-cur* v) 0 (aref *n2v-pass* v) 0
        (aref *n2v-cont* v) 0 (aref *n2v-pos* v) 0d0 (aref *n2v-decoded* v) 0 (aref *n2v-data* v) 0)
  (when (= ports 1)
    (setf (aref *n2v-ch* v) 0 (aref *n2v-wtype* v) 0 (aref *n2v-wrate* v) 0 (aref *n2v-pitch* v) #x3F800000
          (aref *n2v-mcount0* v) 0 (aref *n2v-mcount1* v) 0 (aref *n2v-mute* v) 0 (aref *n2v-bypass* v) 0
          (aref *n2v-dsp-gain* v) #x3F800000 (aref *n2v-reverb-preset* v) 0)
    (dotimes (p 8)
      (let ((i (+ (* v 8) p)))
        (setf (aref *n2p-matrix* i) #xFFFFFFFF (aref *n2p-volume* i) #x3F800000 (aref *n2p-delay* i) 0
              (aref *n2p-input* i) 0 (aref *n2p-dest* i) 0))))
  nil)
(defhle "libSceNgs2" "sceNgs2VoiceReset" :ret :i32 :args ((h :u64))
  (let ((v (n2-voice h)))
    (if (= v +n2-voices+) +n2-voice-handle+ (progn (n2-voice-reset v 1) 0))))
(defun n2-sampler-p (v) (declare (type u32 v)) (let ((id (aref *n2r-id* *n2-vrack*))) (or (= id #x1000) (= id #x4001))))

(defun n2-event (v e)
  "event E on voice V (its rack in *n2-vrack*) -> 0 or its error"
  (declare (type u32 v) (type u64 e))
  (let ((st (aref *n2v-state* v)))
    (cond ((and (= e 1) (= (aref *n2v-ch* v) 0)) +n2-voice-access+)
          ((= e 1)
           (when (or (= st 0) (= st 11) (and (n2-sampler-p v) (or (= st 3) (= st 5))))
             (setf (aref *n2v-state* v) 3 (aref *n2v-cur* v) 0 (aref *n2v-pass* v) 0 (aref *n2v-pos* v) 0d0
                   (aref *n2v-decoded* v) 0))
           0)
          ((= e 2) (when (or (= st 3) (= st 5)) (setf (aref *n2v-state* v) 11)) 0)
          ((or (= e 4) (= e 8)) (setf (aref *n2v-state* v) 0) 0)
          ((= e 16) (when (= st 3) (setf (aref *n2v-state* v) 5)) 0)
          ((= e 32) (when (= st 5) (setf (aref *n2v-state* v) 3)) 0)
          (t +n2-param-id+))))                                         ; *unverified*: an unknown event

(defun n2-matrix-set (v m n levels)
  (declare (type u32 v) (type u64 m n levels))
  (when (< m 2)
    (let ((k (min n +n2-levels+)) (base (* (+ (* v 2) m) +n2-levels+)))
      (if (= m 0) (setf (aref *n2v-mcount0* v) k) (setf (aref *n2v-mcount1* v) k))
      (dotimes (i k) (setf (aref *n2m-level* (+ base i)) (if (= levels 0) 0 (mem-read 32 (+ levels (* 4 i)) :le))))))
  nil)

;; Ngs2SamplerVoiceWaveformBlocksParam: data #x8, flags #x10 (1 CONTINUE, 2 APPEND, 4 RESET), count
;; #x14, blocks #x18; Ngs2WaveformBlock (40 bytes): offset, size, repeats #x10, skip, samples #x18,
;; user data #x20. A block's samples: its own, else its bytes over a frame's (PCM)
(defun n2-frame-bytes (v)
  (declare (type u32 v))
  (* (max 1 (aref *n2v-ch* v))
     (case (aref *n2v-wtype* v) (#x11 1) ((#x12 #x13) 2) (#x14 3) ((#x16 #x18 #x19) 4) (#x1A 8) (otherwise 0))))
(defun n2-add-blocks (v p)
  (declare (type u32 v) (type u64 p))
  (let* ((flags (mem-read 32 (+ p #x10) :le)) (n (mem-read 32 (+ p #x14) :le)) (b (mem-read 64 (+ p #x18) :le))
         (limit (min +n2-blocks+ (max 1 (aref *n2r-nblk* *n2-vrack*)))) (r 0))
    (when (or (/= (logand flags 4) 0) (and (= (logand flags 2) 0) (= (aref *n2v-state* v) 0)))
      (setf (aref *n2v-nblk* v) 0 (aref *n2v-cur* v) 0 (aref *n2v-pass* v) 0 (aref *n2v-pos* v) 0d0))
    (setf (aref *n2v-cont* v) (logand flags 1) (aref *n2v-data* v) (mem-read 64 (+ p 8) :le))
    (dotimes (i n)
      (let ((k (aref *n2v-nblk* v)) (a (+ b (* 40 i))))
        (if (>= k limit)
            (setq r +n2-full-blocks+)
            (let* ((size (mem-read 64 (+ a 8) :le)) (ns (mem-read 32 (+ a #x18) :le)) (fb (n2-frame-bytes v))
                   (j (+ (* v +n2-blocks+) k)))
              (setf (aref *n2b-samples* j) (if (and (= ns 0) (/= fb 0)) (wrap 32 (floor size fb)) ns)
                    (aref *n2b-repeats* j) (mem-read 32 (+ a #x10) :le)
                    (aref *n2b-user* j) (mem-read 64 (+ a #x20) :le) (aref *n2b-size* j) size
                    (aref *n2b-offset* j) (mem-read 64 a :le)
                    (aref *n2v-nblk* v) (+ k 1))))))
    r))

(defun n2-param (v p)
  "one parameter at P on voice V -> 0 or its error"
  (declare (type u32 v) (type u64 p))
  (let ((id (mem-read 32 (+ p 4) :le)) (np (aref *n2r-ports* *n2-vrack*)))
    (cond ((= id 1) (n2-matrix-set v (mem-read 32 (+ p 8) :le) (mem-read 32 (+ p 12) :le) (mem-read 64 (+ p 16) :le)) 0)
          ((and (>= id 2) (<= id 5))
           (let ((port (mem-read 32 (+ p 8) :le)))
             (if (>= port (max np 1))
                 #x804A8357                                             ; INVALID_VOICE_OUTPUT_INDEX
                 (let ((i (+ (* v 8) port)))
                   (case id
                     (2 (setf (aref *n2p-volume* i) (mem-read 32 (+ p 12) :le)))
                     (3 (setf (aref *n2p-matrix* i) (mem-read 32 (+ p 12) :le)))
                     (4 (setf (aref *n2p-delay* i) (mem-read 32 (+ p 12) :le)))
                     (otherwise (setf (aref *n2p-input* i) (mem-read 32 (+ p 12) :le) (aref *n2p-dest* i) (mem-read 64 (+ p 16) :le))))
                   0))))
          ((= id 6) (n2-event v (mem-read 32 (+ p 8) :le)))
          ((or (= id #x10000000) (= id #x40010000))
           (n2-voice-reset v 1)
           (setf (aref *n2v-wtype* v) (mem-read 32 (+ p 8) :le) (aref *n2v-ch* v) (mem-read 32 (+ p 12) :le)
                 (aref *n2v-wrate* v) (mem-read 32 (+ p 16) :le))
           0)
          ((or (= id #x10000001) (= id #x40010001)) (n2-add-blocks v p))
          ((or (= id #x10000004) (= id #x40010004))
           (let ((j (+ (* v +n2-blocks+) (aref *n2v-cur* v))))
             (when (< (aref *n2v-cur* v) (aref *n2v-nblk* v)) (setf (aref *n2b-repeats* j) 0))
             0))
          ((or (= id #x10000005) (= id #x40010005)) (setf (aref *n2v-pitch* v) (mem-read 32 (+ p 8) :le)) 0)
          ((or (= id #x10000006) (= id #x20000002) (= id #x30000002))
           (setf (aref *n2v-dsp-gain* v) (mem-read 32 (+ p 8) :le)) 0)
          ((or (= id #x10000007) (= id #x20000003) (= id #x20010002) (= id #x30000003))
           (setf (aref *n2v-bypass* v) (mem-read 32 (+ p 8) :le)) 0)
          ((or (= id #x20000001) (= id #x30000001))
           (setf (aref *n2v-mute* v) (mem-read 32 (+ p 8) :le)) 0)
          ((= id #x20010001)
           (setf (aref *n2v-reverb-preset* v) (mem-read 32 (+ p 8) :le)) 0)
          ((or (= id #x20000000) (= id #x30000000))
           (n2-voice-reset v 1) (setf (aref *n2v-ch* v) (mem-read 32 (+ p 8) :le)) 0)
          ((or (= id #x20010000) (= id #x40020000) (= id #x40030000))
           (n2-voice-reset v 1) (setf (aref *n2v-ch* v) (mem-read 32 (+ p 12) :le)) 0)
          (t 0))))                                                       ; other DSP effects: stored or ignored

;; (voice param-list): Ngs2VoiceParamHeader {u16 size, s16 next (bytes to the next, 0: the last), u32 id}
(defhle "libSceNgs2" "sceNgs2VoiceControl" :ret :i32 :args ((h :u64) (list :addr))
  (if (= list 0)
      +n2-null-param-list+
      (let ((v (n2-voice h)) (r 0) (p list) (more 1))
        (if (= v +n2-voices+)
            +n2-voice-handle+
            (progn (loop while (and (= more 1) (= r 0))
                         do (setq r (n2-param v p))
                            (let ((next (sext 16 (mem-read 16 (+ p 2) :le))))
                              (if (= next 0) (setq more 0) (setq p (wrap 64 (+ p next))))))
                   r)))))
;; (voice commands count): Ngs2VoiceCommand (16 bytes: id, flags, type, count, value); the event
;; commands taken as events, the others not known (taken, not applied)
(defhle "libSceNgs2" "sceNgs2VoiceRunCommands" :ret :i32 :args ((h :u64) (cmds :addr) (n :usize))
  (let ((v (n2-voice h)))
    (cond ((= v +n2-voices+) +n2-voice-handle+)
          ((= n 0) 0)
          ((= cmds 0) +n2-out-address+)
          (t 0))))

(defun n2-state-flags (v)
  (declare (type u32 v))
  (let ((st (aref *n2v-state* v)))
    (logior st (if (and (= st 3) (= (aref *n2v-cont* v) 1) (>= (aref *n2v-cur* v) (aref *n2v-nblk* v)) (n2-sampler-p v)) #x20 0)
            (if (and (= st 5) (n2-sampler-p v)) 2 0))))
(defhle "libSceNgs2" "sceNgs2VoiceGetStateFlags" :ret :i32 :args ((h :u64) (out :addr))
  (if (= out 0)
      +n2-out-address+
      (let ((v (n2-voice h)))
        (if (= v +n2-voices+) +n2-voice-handle+ (progn (mem-write 32 out (n2-state-flags v) :le) 0)))))
;; (voice state size): Ngs2VoiceState {flags, error} (8); a sampler's (56): envelope and peak f32,
;; decoded samples u64 #x18, decoded bytes #x20, user data #x28, waveform data #x30; a submixer's (20)
;; heights; a custom sampler's (48) decoded samples #x10; a custom mastering's 8 or more (zeros after)
(defhle "libSceNgs2" "sceNgs2VoiceGetState" :ret :i32 :args ((h :u64) (state :addr) (size :usize))
  (let ((v (n2-voice h)))
    (cond ((= v +n2-voices+) +n2-voice-handle+)
          ((< size 8) +n2-out-size+)
          ((= state 0) +n2-out-address+)
          (t (let* ((id (aref *n2r-id* *n2-vrack*)) (want (case id (#x1000 56) (#x2000 20) (#x4001 48) (otherwise 8))))
               (if (if (= id #x4003) (< size 8) (/= size want))
                   +n2-out-size+
                   (let ((flags (n2-state-flags v)) (cur (min (aref *n2v-cur* v) (max 1 (aref *n2v-nblk* v)))))
                     (n2-zero state size)
                     (mem-write 32 state flags :le)
                     (cond ((= id #x1000)
                            (when (/= (aref *n2v-state* v) 0)
                              (mem-write 32 (+ state 8) #x3F800000 :le)
                              (mem-write 64 (+ state #x18) (aref *n2v-decoded* v) :le)
                              (mem-write 64 (+ state #x20) (* (aref *n2v-decoded* v) (n2-frame-bytes v)) :le)
                              (when (> (aref *n2v-nblk* v) 0)
                                (mem-write 64 (+ state #x28) (aref *n2b-user* (+ (* v +n2-blocks+) (- cur (if (>= (aref *n2v-cur* v) (aref *n2v-nblk* v)) 1 0)))) :le))
                              (mem-write 64 (+ state #x30) (aref *n2v-data* v) :le)))
                           ((= id #x4001) (when (/= (aref *n2v-state* v) 0) (mem-write 64 (+ state #x10) (aref *n2v-decoded* v) :le)))
                           (t nil))
                     0)))))))
;; (voice port info size): Ngs2VoicePortInfo (24 bytes): matrix s32, volume f32, delay, input, dest
(defhle "libSceNgs2" "sceNgs2VoiceGetPortInfo" :ret :i32 :args ((h :u64) (port :u32) (info :addr) (size :usize))
  (cond ((= info 0) +n2-out-address+)
        ((< size 24) +n2-out-size+)
        (t (let ((v (n2-voice h)))
             (if (= v +n2-voices+)
                 +n2-voice-handle+
                 (let ((i (+ (* v 8) (logand port 7))))
                   (mem-write 32 info (aref *n2p-matrix* i) :le) (mem-write 32 (+ info 4) (aref *n2p-volume* i) :le)
                   (mem-write 32 (+ info 8) (aref *n2p-delay* i) :le) (mem-write 32 (+ info 12) (aref *n2p-input* i) :le)
                   (mem-write 64 (+ info 16) (aref *n2p-dest* i) :le)
                   0))))))
;; (voice matrix info size): Ngs2VoiceMatrixInfo (5480 bytes): levels, f32[37 x 37]
(defhle "libSceNgs2" "sceNgs2VoiceGetMatrixInfo" :ret :u64 :args ((h :u64) (m :u64) (info :u64) (size :u64))
  (cond ((= info 0) +n2-out-address+)
        ((< size 5480) +n2-out-size+)
        (t (let ((v (n2-voice h)))
             (if (= v +n2-voices+)
                 +n2-voice-handle+
                 (let* ((m (wrap 32 m)) (n (cond ((= m 0) (aref *n2v-mcount0* v)) ((= m 1) (aref *n2v-mcount1* v)) (t 0))))
                   (n2-zero info 5480)
                   (mem-write 32 info n :le)
                   (dotimes (i n) (mem-write 32 (+ info 4 (* 4 i)) (aref *n2m-level* (+ (* (+ (* v 2) m) +n2-levels+) i)) :le))
                   0))))))
(defhle "libSceNgs2" "sceNgs2VoiceGetOwner" :ret :u64 :args ((h :u64) (rack :u64) (idx :u64))
  (let ((v (n2-voice h)))
    (cond ((= v +n2-voices+) +n2-voice-handle+)
          ((or (= rack 0) (= idx 0)) +n2-out-address+)
          (t (mem-write 64 rack (aref *n2r-h* *n2-vrack*) :le)
             (mem-write 32 idx (- v (aref *n2r-first* *n2-vrack*)) :le)
             0))))
;; (voice id info size): #x4001 the channels {u32, reserved}
(defhle "libSceNgs2" "sceNgs2VoiceQueryInfo" :ret :i32 :args ((h :u64) (id :u32) (info :addr) (size :usize))
  (if (= info 0)
      +n2-out-address+
      (let ((v (n2-voice h)))
        (cond ((= v +n2-voices+) +n2-voice-handle+)
              ((/= (wrap 32 id) #x4001) +n2-param-id+)                   ; *unverified*: another id
              ((/= size 8) +n2-out-size+)
              (t (mem-write 32 info (aref *n2v-ch* v) :le) (mem-write 32 (+ info 4) 0 :le) 0)))))

;;; ---- render ---------------------------------------------------------------------------------------------
;;; Ngs2RenderBufferInfo (24 bytes): buffer, size, waveform type #x10 (i16 or f32, either order),
;;; channels; at most 31. A grain of silence in each; then every voice of the system moves on a grain.

(defun n2-advance (v grain srate)
  (declare (type u32 v) (type u64 grain srate))
  (let ((st (aref *n2v-state* v)))
    (cond ((= st 11) (setf (aref *n2v-state* v) 0))
          ((and (= st 3) (n2-sampler-p v))
           (let* ((pitch (float (bits-f32 (aref *n2v-pitch* v)) 1d0))
                  (rate (if (= (aref *n2v-wrate* v) 0) srate (aref *n2v-wrate* v)))
                  (left (* (float grain 1d0) (/ (float rate 1d0) (float (max 1 srate) 1d0)) (max 0d0 pitch)))
                  (moved 0d0))
             (declare (type double-float pitch left moved))
             (loop while (and (> left 0d0) (< (aref *n2v-cur* v) (aref *n2v-nblk* v)))
                   do (let* ((j (+ (* v +n2-blocks+) (aref *n2v-cur* v)))
                             (n (float (aref *n2b-samples* j) 1d0))
                             (room (- n (aref *n2v-pos* v))))
                        (if (> room left)
                            (setf (aref *n2v-pos* v) (+ (aref *n2v-pos* v) left) moved (+ moved left) left 0d0)
                            (let ((reps (aref *n2b-repeats* j)))
                              (setq left (- left (max room 0d0)) moved (+ moved (max room 0d0)))
                              (setf (aref *n2v-pos* v) 0d0 (aref *n2v-pass* v) (+ (aref *n2v-pass* v) 1))
                              (when (or (= reps #xFFFFFFFF) (< (aref *n2v-pass* v) reps))
                                (when (= n 0d0) (setq left 0d0)))       ; an empty block for ever: no progress
                              (unless (or (= reps #xFFFFFFFF) (< (aref *n2v-pass* v) reps))
                                (setf (aref *n2v-cur* v) (+ (aref *n2v-cur* v) 1) (aref *n2v-pass* v) 0))))))
             (setf (aref *n2v-decoded* v) (+ (aref *n2v-decoded* v) (fcvt-to-int :f64 :rtz (f64-bits moved) 0 #xFFFFFFFF)))
             (when (and (>= (aref *n2v-cur* v) (aref *n2v-nblk* v)) (= (aref *n2v-cont* v) 0))
               (setf (aref *n2v-state* v) 0))))
          (t nil))
    nil))

(defun n2-mix-voice (v grain srate dst dst-size dst-ty dst-ch)
  "mix active PCM sampler voice V (s16le #x12 or f32le #x18) into render buffer DST before advancing"
  (declare (type u32 v) (type u64 grain srate dst dst-size dst-ty dst-ch))
  (let ((wt (aref *n2v-wtype* v)) (data (aref *n2v-data* v)) (cur (aref *n2v-cur* v)))
    (when (and (= (aref *n2v-state* v) 3) (n2-sampler-p v) (= (aref *n2v-mute* v) 0)
               (/= dst 0) (/= data 0) (< cur (aref *n2v-nblk* v))
               (or (= wt #x12) (= wt #x18)) (or (= dst-ty #x12) (= dst-ty #x18))
               (> dst-ch 0))
      (let* ((j (+ (* v +n2-blocks+) cur))
             (blk-samples (aref *n2b-samples* j))
             (blk-off (aref *n2b-offset* j))
             (src-ch (max 1 (aref *n2v-ch* v)))
             (src-sb (if (= wt #x18) 4 2))
             (dst-sb (if (= dst-ty #x18) 4 2))
             (pitch (float (bits-f32 (aref *n2v-pitch* v)) 1d0))
             (rate (if (= (aref *n2v-wrate* v) 0) srate (aref *n2v-wrate* v)))
             (step (* (/ (float rate 1d0) (float (max 1 srate) 1d0)) (max 0d0 pitch)))
             (pos (aref *n2v-pos* v))
             (vol (* (bits-f32 (aref *n2p-volume* (* v 8))) (bits-f32 (aref *n2v-dsp-gain* v))))
             (max-frames (min grain (floor dst-size (* dst-ch dst-sb)))))
        (declare (type u64 blk-samples blk-off src-ch src-sb dst-sb max-frames)
                 (type double-float pitch step pos) (type single-float vol))
        (when (and (> blk-samples 0) (/= vol 0f0))
          (dotimes (i max-frames)
            (let ((idx (fcvt-to-int :f64 :rtz (f64-bits pos) 0 #xFFFFFFFF)))
              (when (< idx blk-samples)
                (dotimes (c dst-ch)
                  (let* ((sc (if (< c src-ch) c (mod c src-ch)))
                         (saddr (+ data blk-off (* (+ (* idx src-ch) sc) src-sb)))
                         (sv (* vol (if (= wt #x18)
                                        (bits-f32 (mem-read 32 saddr :le))
                                        (/ (float (sext 16 (mem-read 16 saddr :le)) 1f0) 32768f0))))
                         (daddr (+ dst (* (+ (* i dst-ch) c) dst-sb))))
                    (if (= dst-ty #x18)
                        (let ((cur-v (bits-f32 (mem-read 32 daddr :le))))
                          (mem-write 32 daddr (f32-bits (+ cur-v sv)) :le))
                        (let* ((cur-s (sext 16 (mem-read 16 daddr :le)))
                               (add-s (aud-f32-s16 sv))
                               (sum (max -32768 (min 32767 (+ cur-s add-s)))))
                          (mem-write 16 daddr (wrap 16 sum) :le)))))))
            (setq pos (+ pos step)))))))
  nil)

(defhle "libSceNgs2" "sceNgs2SystemRender" :ret :i32 :args ((h :u64) (bufs :addr) (n :u32))
  (let ((s (n2-sys h)) (n (wrap 32 n)))
    (cond ((= s +n2-systems+) +n2-system-handle+)
          ((> n 31) +n2-num-render-buffers+)
          ((or (= bufs 0) (= n 0)) +n2-render-buffer+)                   ; *unverified* ([ANYPS5] stops)
          (t (let ((r 0) (grain (aref *n2s-grain* s)))
               (dotimes (i n)
                 (let ((ty (mem-read 32 (+ bufs (* 24 i) 16) :le)))
                   (unless (or (= ty #x12) (= ty #x13) (= ty #x18) (= ty #x19)) (setq r +n2-waveform-type+))))
               (when (= r 0)
                 (dotimes (i n)
                   (let* ((b (+ bufs (* 24 i))) (p (mem-read 64 b :le)) (size (mem-read 64 (+ b 8) :le))
                          (ty (mem-read 32 (+ b 16) :le)) (ch (mem-read 32 (+ b 20) :le)))
                     (when (/= p 0) (n2-zero p (min size (* grain (max 1 ch) (if (< ty #x18) 2 4)))))))
                 (let ((p0 (mem-read 64 bufs :le)) (sz0 (mem-read 64 (+ bufs 8) :le))
                       (ty0 (mem-read 32 (+ bufs 16) :le)) (ch0 (mem-read 32 (+ bufs 20) :le)))
                   (dotimes (rk +n2-racks+)
                     (when (and (/= (aref *n2r-h* rk) 0) (= (aref *n2r-sys* rk) s))
                       (setq *n2-vrack* rk)
                       (setf (aref *n2r-renders* rk) (+ (aref *n2r-renders* rk) 1))
                       (dotimes (k (aref *n2r-nv* rk))
                         (let ((vi (+ (aref *n2r-first* rk) k)))
                           (n2-mix-voice vi grain (aref *n2s-rate* s) p0 sz0 ty0 ch0)
                           (n2-advance vi grain (aref *n2s-rate* s)))))))
                 (setf (aref *n2s-renders* s) (+ (aref *n2s-renders* s) 1)))
               r)))))

;; (handle commands count): Ngs2CommandRecord (16 bytes); system commands #xF00000..#xF00006, rack
;; #xF10000..#xF10002 (others PARAM_ID): checked, not applied (their effects not known here)
(defhle "libSceNgs2" "sceNgs2SystemRunCommands" :ret :i32 :args ((h :u64) (cmds :addr) (n :usize))
  (cond ((= (n2-sys h) +n2-systems+) +n2-system-handle+)
        ((= n 0) 0)
        ((= cmds 0) +n2-out-address+)
        (t 0)))
(defhle "libSceNgs2" "sceNgs2RackRunCommands" :ret :i32 :args ((h :u64) (cmds :addr) (n :usize))
  (cond ((= (n2-rack h) +n2-racks+) +n2-rack-handle+)
        ((= n 0) 0)
        ((= cmds 0) +n2-out-address+)
        (t (let ((r 0))
             (dotimes (i n)
               (let ((c (logand (mem-read 32 (+ cmds (* 16 i)) :le) #xFFFFFF)))
                 (when (or (< c #xF10000) (> c #xF10002)) (setq r +n2-param-id+))))
             r))))

;;; ---- the library's host jobs (the handlers a job scheduler option names): jobs here run in the
;;; render, so these keep nothing: a pool's handle is its buffer; a submit runs nothing (only the
;;; library submits, and it renders itself); a destroy of no pool #x804A8420

(defhle "libSceNgs2" "#++9P8-1AxlU" :ret :u64 :args ((o :u64) (idx :u64) (info :u64))                 ; QueryHostJobs
  (when (/= info 0) (n2-zero info 64) (mem-write 64 (+ info 8) 64 :le))
  0)
(defhle "libSceNgs2" "#m-dafjizNs0" :ret :u64 :args ((o :u64) (idx :u64) (info :u64) (out :u64))             ; InitHostJobs
  (if (= out 0) +n2-out-address+ (progn (mem-write 64 out (if (= info 0) 0 (mem-read 64 info :le)) :le) 0)))
(defhle "libSceNgs2" "#VxhGgnceDu8" :ret :u64 :args ((h :u64)) (if (= h 0) #x804A8420 0))   ; DestroyHostJobs
(defhle "libSceNgs2" "#KbYx+cQCOx8" :ret :u64 :args ((h :u64) (fn :u64) (ctx :u64) (n :u64)) 0)              ; SubmitHostJobs
(defhle "libSceNgs2" "#Fbk1fS1Mbrg" :ret :u64 :args ((h :u64)) 0)                       ; FlushHostJobs
(defhle "libSceNgs2" "#d8-aZgCwaO0" :ret :u64 :args ((h :u64)) 0)                       ; JoinHostJobs
(defhle "libSceNgs2" "#Lw6tDzYbk2M" :ret :u64 :args ((ctx :u64)) 0)                     ; HostJobWorker
(defhle "libSceNgs2" "#YfV442WyMsI" :ret :u64 :args ((ctx :u64) (idx :u64)) 0)                 ; RunRenderJob

;;; ---- report handlers: kept (no report is made here) -----------------------------------------------
(declaim (type u64 *n2-reports*))
(defparameter *n2-reports* 0)
(defhle "libSceNgs2" "sceNgs2ReportRegisterHandler" :ret :u64 :args ((type :u64) (fn :u64) (user :u64) (out :u64))
  (cond ((= out 0) +n2-out-address+)
        ((= fn 0) +n2-out-address+)                                      ; *unverified* ([ANYPS5] stops)
        (t (setq *n2-reports* (+ *n2-reports* 1)) (mem-write 64 out (+ #x4E320000 *n2-reports*) :le) 0)))
(defhle "libSceNgs2" "sceNgs2ReportUnregisterHandler" :ret :u64 :args ((h :u64)) 0)

;;; ---- waveforms ---------------------------------------------------------------------------------------
;;; Ngs2WaveformFormat (24 bytes): type, channels, rate, ATRAC9 configuration (its 4 bytes, the first
;;; the highest), frame offset, margin. A PCM sample's bytes by type #x10..#x1B: 1 1 2 2 3 3 4 4 4 4 8 8;
;;; a VAG frame 16 bytes a channel for 28 samples; an ATRAC9 super frame by its configuration (as
;;; sceAjmDecAt9ParseConfigData reads it, *unverified*). A block for samples POS..POS+N: PCM its bytes;
;;; VAG its whole frames; ATRAC9 its whole super frames from a frame before (the decoder's delay),
;;; the samples before POS to skip.

(defconstant +n2-wf-data+ #x804A8430)
(defconstant +n2-wf-format+ #x804A8431)
(defconstant +n2-wf-unknown+ #x804A8432)

(defun n2-pcm-bytes (ty)
  (declare (type u64 ty))
  (case ty ((#x10 #x11) 1) ((#x12 #x13) 2) ((#x14 #x15) 3) ((#x16 #x17 #x18 #x19) 4) ((#x1A #x1B) 8) (otherwise 0)))

;; an ATRAC9 configuration CFG -> 1 and its super frame bytes, frames a super frame, frame samples,
;; rate and channels in these; 0 when it is none
(defn2-table 1 u32 *n2-a9-sfb* *n2-a9-units* *n2-a9-fs* *n2-a9-rate* *n2-a9-ch*)
(defun n2-at9 (cfg)
  (declare (type u64 cfg))
  (let* ((v (logand cfg #xFFFFFF)) (rate (ldb (byte 4 20) v)) (chcfg (ldb (byte 3 17) v)) (sf (ldb (byte 2 3) v))
         (pow (if (< (mod rate 8) 2) 6 (if (< (mod rate 8) 5) 7 8))))
    (if (or (/= (ldb (byte 8 24) cfg) #xFE) (logbitp 16 v) (> chcfg 5))
        0
        (progn (setf (aref *n2-a9-sfb* 0) (ash (+ 1 (ldb (byte 11 5) v)) sf) (aref *n2-a9-units* 0) (ash 1 sf)
                     (aref *n2-a9-fs* 0) (ash 1 pow) (aref *n2-a9-rate* 0) (ajm-at9-rate rate)
                     (aref *n2-a9-ch* 0) (case chcfg (0 1) (3 6) (4 8) (5 4) (otherwise 2)))
               1))))

;; Ngs2WaveformBlock B for samples POS..POS+N of a waveform (TY, CH, CFG) -> 0 or its error
(defun n2-block (b ty ch cfg pos n)
  (declare (type u64 b ty ch cfg pos n))
  (n2-zero b 40)
  (cond ((/= (n2-pcm-bytes ty) 0)
         (let ((stride (* ch (n2-pcm-bytes ty))))
           (mem-write 64 b (* pos stride) :le) (mem-write 64 (+ b 8) (* n stride) :le) (mem-write 32 (+ b #x18) n :le)
           0))
        ((= ty #x1C)
         (let* ((fb (* 16 ch)) (first (floor pos 28)) (past (floor (+ pos n 27) 28)))
           (mem-write 64 b (* first fb) :le) (mem-write 64 (+ b 8) (* (- past first) fb) :le)
           (mem-write 32 (+ b #x18) (* (- past first) 28) :le)
           0))
        ((/= ty #x40) +n2-wf-unknown+)
        ((= (n2-at9 cfg) 0) +n2-wf-format+)
        (t (let* ((fs (aref *n2-a9-fs* 0)) (sfs (* fs (aref *n2-a9-units* 0))) (sfb (aref *n2-a9-sfb* 0))
                  (first (floor pos sfs)) (lead (+ fs pos)) (past (floor (+ n lead sfs -1) sfs)))
             (mem-write 64 b (* first sfb) :le) (mem-write 64 (+ b 8) (* (- past first) sfb) :le)
             (mem-write 32 (+ b #x14) (- lead (* first sfs)) :le) (mem-write 32 (+ b #x18) n :le)
             0))))

(defhle "libSceNgs2" "sceNgs2CalcWaveformBlock" :ret :i32 :args ((fmt :addr) (pos :u32) (n :u32) (b :addr))
  (cond ((= b 0) +n2-out-address+)
        ((= fmt 0) +n2-wf-format+)
        (t (n2-block b (mem-read 32 fmt :le) (mem-read 32 (+ fmt 4) :le) (mem-read 32 (+ fmt 12) :le) (wrap 32 pos) (wrap 32 n)))))
;; (format *frame-bytes *frame-samples *units-a-frame *delay-samples)
(defhle "libSceNgs2" "sceNgs2GetWaveformFrameInfo" :ret :u64 :args ((fmt :u64) (fsize :u64) (fsamples :u64) (units :u64) (delay :u64))
  (if (or (= fsize 0) (= fsamples 0) (= units 0) (= delay 0))
      +n2-out-address+
      (let ((ty (if (= fmt 0) 0 (mem-read 32 fmt :le))) (ch (if (= fmt 0) 0 (mem-read 32 (+ fmt 4) :le)))
            (rate (if (= fmt 0) 0 (mem-read 32 (+ fmt 8) :le))))
        (cond ((or (= ch 0) (> ch 8) (= rate 0) (> rate 192000)) +n2-wf-format+)
              ((= ty #x40)
               (if (or (= (n2-at9 (mem-read 32 (+ fmt 12) :le)) 0) (/= (aref *n2-a9-ch* 0) ch) (/= (aref *n2-a9-rate* 0) rate))
                   +n2-wf-format+
                   (progn (mem-write 32 fsize (aref *n2-a9-sfb* 0) :le)
                          (mem-write 32 fsamples (* (aref *n2-a9-fs* 0) (aref *n2-a9-units* 0)) :le)
                          (mem-write 32 units (aref *n2-a9-units* 0) :le) (mem-write 32 delay (aref *n2-a9-fs* 0) :le)
                          0)))
              ((= ty #x1C)                                                  ; *unverified* ([ANYPS5]: PCM only)
               (mem-write 32 fsize (* 16 ch) :le) (mem-write 32 fsamples 28 :le) (mem-write 32 units 1 :le) (mem-write 32 delay 0 :le) 0)
              ((= (n2-pcm-bytes ty) 0) +n2-wf-unknown+)
              (t (mem-write 32 fsize (* ch (n2-pcm-bytes ty)) :le) (mem-write 32 fsamples 1 :le)
                 (mem-write 32 units 1 :le) (mem-write 32 delay 0 :le) 0)))))

;;; Ngs2WaveformInfo (232 bytes): the format, data offset #x18 and size, loop begin #x20 and end, samples
;;; #x28, unit bytes and samples, units a frame, frame bytes #x38 and samples, delay #x40, blocks #x44,
;;; 4 blocks #x48. A VAG ("VAGp", big-endian: data size #xC, rate #x10, channels at #x1E) from #x30;
;;; its loop by the frames' flags (3 the end, 6 the start; none when the second frame's flag has bit 1
;;; clear, which drops the last frame). A RIFF WAVE: "fmt " (1 PCM, 3 float, #xFFFE extensible with the
;;; PCM or the ATRAC9 sub-format), "fact" (ATRAC9: samples, skip at 8), "smpl" (its first loop at #x2C,
;;; inclusive end) and "data". A loop gives blocks before, in (for ever) and after it.

(defun n2-info-add (info pos n reps)
  (declare (type u64 info pos n reps))
  (let ((k (mem-read 32 (+ info #x44) :le)))
    (when (< k 4)
      (let ((b (+ info #x48 (* 40 k))))
        (n2-block b (mem-read 32 info :le) (mem-read 32 (+ info 4) :le) (mem-read 32 (+ info 12) :le) pos n)
        (mem-write 64 b (+ (mem-read 64 b :le) (mem-read 32 (+ info #x18) :le)) :le)
        (mem-write 32 (+ b #x10) reps :le)
        (mem-write 32 (+ info #x44) (+ k 1) :le))))
  nil)
(defun n2-info-loop (info begin end)
  "the loop BEGIN..END: the blocks around it, when it is in the samples"
  (declare (type u64 info begin end))
  (let ((n (mem-read 32 (+ info #x28) :le)))
    (mem-write 32 (+ info #x20) begin :le) (mem-write 32 (+ info #x24) end :le)
    (when (and (> end begin) (<= end n))
      (n2-zero (+ info #x44) (+ 4 160))
      (when (/= begin 0) (n2-info-add info 0 begin 0))
      (n2-info-add info begin (- end begin) #xFFFFFFFF)
      (when (/= end n) (n2-info-add info end (- n end) 0))))
  nil)
(defun n2-info-format (info ty ch rate cfg)
  (declare (type u64 info ty ch rate cfg))
  (mem-write 32 info ty :le) (mem-write 32 (+ info 4) ch :le) (mem-write 32 (+ info 8) rate :le) (mem-write 32 (+ info 12) cfg :le)
  nil)
(defun n2-info-units (info usize usamples units fsize fsamples delay)
  (declare (type u64 info usize usamples units fsize fsamples delay))
  (mem-write 32 (+ info #x2C) usize :le) (mem-write 32 (+ info #x30) usamples :le) (mem-write 32 (+ info #x34) units :le)
  (mem-write 32 (+ info #x38) fsize :le) (mem-write 32 (+ info #x3C) fsamples :le) (mem-write 32 (+ info #x40) delay :le)
  nil)

(defun n2-parse-vag (d size info)
  (declare (type u64 d size info))
  (if (< size #x30)
      +n2-wf-data+
      (let* ((ch (max 1 (mem-read 8 (+ d #x1E)))) (fb (* 16 ch)) (dsize (mem-read 32 (+ d #xC))) (payload (- size #x30)))
        (if (or (> dsize payload) (< payload (+ fb 16)))
            +n2-wf-data+
            (let* ((drops (= (logand (mem-read 8 (+ d #x30 fb 1)) 2) 0))
                   (last (if (= dsize 0) 0 (floor (- dsize 1) fb))))
              (if (and (not drops) (/= dsize 0) (> (+ (* last fb) 16) payload))
                  +n2-wf-data+
                  (let ((n (* (floor dsize fb) 28)) (begin 0) (end 0))
                    (n2-info-format info #x1C ch (mem-read 32 (+ d #x10)) 0)
                    (mem-write 32 (+ info #x18) #x30 :le) (mem-write 32 (+ info #x1C) dsize :le)
                    (n2-info-units info fb 28 1 fb 28 0)
                    (if drops
                        (setq n (if (>= n 28) (- n 28) 0))
                        (when (/= dsize 0)
                          (dotimes (f (+ last 1))
                            (let ((flag (logand (mem-read 8 (+ d #x30 (* f fb) 1)) 15)))
                              (cond ((= flag 3) (setq end (* (+ f 1) 28)))
                                    ((= flag 6) (setq begin (* f 28))))))))
                    (mem-write 32 (+ info #x28) n :le)
                    (n2-info-add info 0 n 0)
                    (when (> end begin) (n2-info-loop info begin end))
                    0)))))))

(defun n2-riff-guid-p (p lo hi)
  (declare (type u64 p lo hi))
  (and (= (mem-read 64 p :le) lo) (= (mem-read 64 (+ p 8) :le) hi)))
(defun n2-parse-riff (d size info)
  (declare (type u64 d size info))
  (cond ((< size 12) +n2-wf-data+)
        ((or (/= (mem-read 32 d :le) #x46464952) (/= (mem-read 32 (+ d 8) :le) #x45564157)) +n2-wf-unknown+)
        (t (let* ((rend (+ 8 (mem-read 32 (+ d 4) :le))) (end (min size rend)) (off 12) (r 0) (more 1)
                  (fmt 0) (fmtn 0) (fact 0) (factn 0) (smpl 0) (smpln 0) (doff 0) (dn 0))
             (loop while (and (= more 1) (<= (+ off 8) end))
                   do (let* ((tag (mem-read 32 (+ d off) :le)) (n (mem-read 32 (+ d off 4) :le)) (pay (+ off 8)))
                        (cond ((> n (- rend pay)) (setq r +n2-wf-data+ more 0))
                              ((and (= tag #x61746164) (> n (- end pay))) (setq doff pay dn n more 0))
                              ((> n (- end pay)) (setq r +n2-wf-data+ more 0))
                              (t (case tag
                                   (#x61746164 (setq doff pay dn n))
                                   (#x20746D66 (setq fmt (+ d pay) fmtn n))
                                   (#x74636166 (setq fact (+ d pay) factn n))
                                   (#x6C706D73 (setq smpl (+ d pay) smpln n))
                                   (otherwise nil))
                                 (setq off (+ pay n (logand n 1)))))))
             (cond ((/= r 0) r)
                   ((or (= fmt 0) (= doff 0) (> doff #xFFFFFFFF)) +n2-wf-data+)
                   ((< fmtn 2) +n2-wf-format+)
                   (t (let ((tag (mem-read 16 fmt :le)))
                        (cond ((= tag 1) (n2-parse-pcm fmt fmtn smpl smpln doff dn size info 0))
                              ((= tag 3) (n2-parse-pcm fmt fmtn smpl smpln doff dn size info 1))
                              ((or (/= tag #xFFFE) (< fmtn 40)) +n2-wf-unknown+)
                              ((n2-riff-guid-p (+ fmt 24) #x0010000000000001 #x719B3800AA000080)
                               (n2-parse-pcm fmt fmtn smpl smpln doff dn size info 0))
                              ((n2-riff-guid-p (+ fmt 24) #x4D8D36BA47E142D2 #x6C838C4F6561FC88)
                               (n2-parse-at9 fmt fmtn fact factn smpl smpln doff dn size info))
                              (t +n2-wf-unknown+)))))))))

(defun n2-smpl-loop (smpl smpln)
  "a smpl chunk's first loop, as (begin << 32) | end + 1; 0 when none"
  (declare (type u64 smpl smpln))
  (if (or (= smpl 0) (< smpln 52) (= (mem-read 32 (+ smpl 28) :le) 0))
      0
      (logior (ash (mem-read 32 (+ smpl 44) :le) 32) (wrap 32 (+ 1 (mem-read 32 (+ smpl 48) :le))))))
(defun n2-parse-pcm (fmt fmtn smpl smpln doff dn size info fl)
  (declare (type u64 fmt fmtn smpl smpln doff dn size info fl))
  (if (< fmtn 16)
      +n2-wf-format+
      (let* ((bits (mem-read 16 (+ fmt 14) :le))
             (ty (if (= fl 1) (case bits (32 #x18) (64 #x1A) (otherwise 0)) (case bits (8 #x11) (16 #x12) (24 #x14) (32 #x16) (otherwise 0))))
             (ch (mem-read 16 (+ fmt 2) :le)) (rate (mem-read 32 (+ fmt 4) :le)) (bpf (* ch (floor bits 8))))
        (cond ((= ty 0) +n2-wf-unknown+)
              ((or (= ch 0) (> ch 8) (= rate 0) (> rate 192000) (/= (mem-read 16 (+ fmt 12) :le) bpf)) +n2-wf-format+)
              ((or (> dn (- size doff)) (/= (mod dn bpf) 0)) +n2-wf-data+)
              (t (n2-info-format info ty ch rate 0)
                 (mem-write 32 (+ info #x18) doff :le) (mem-write 32 (+ info #x1C) dn :le)
                 (mem-write 32 (+ info #x28) (floor dn bpf) :le)
                 (n2-info-units info bpf 1 1 bpf 1 0)
                 (n2-info-add info 0 (floor dn bpf) 0)
                 (let ((lp (n2-smpl-loop smpl smpln)))
                   (when (/= lp 0) (n2-info-loop info (ash lp -32) (logand lp #xFFFFFFFF))))
                 0)))))
(defun n2-parse-at9 (fmt fmtn fact factn smpl smpln doff dn size info)
  (declare (type u64 fmt fmtn fact factn smpl smpln doff dn size info))
  (let ((cfg (if (>= fmtn 52) (mem-read 32 (+ fmt 44)) 0)))
    (cond ((or (< fmtn 52) (= fact 0) (< factn 12)) +n2-wf-format+)
          ((> dn (- size doff)) +n2-wf-data+)
          ((or (= (n2-at9 cfg) 0) (/= (mem-read 16 (+ fmt 2) :le) (aref *n2-a9-ch* 0))
               (/= (mem-read 32 (+ fmt 4) :le) (aref *n2-a9-rate* 0)) (/= (mem-read 16 (+ fmt 12) :le) (aref *n2-a9-sfb* 0))
               (/= (mem-read 16 (+ fmt 18) :le) (* (aref *n2-a9-fs* 0) (aref *n2-a9-units* 0))))
           +n2-wf-format+)
          (t (let ((fs (aref *n2-a9-fs* 0)) (units (aref *n2-a9-units* 0)) (sfb (aref *n2-a9-sfb* 0))
                   (n (mem-read 32 fact :le)))
               (n2-info-format info #x40 (aref *n2-a9-ch* 0) (aref *n2-a9-rate* 0) cfg)
               (mem-write 32 (+ info #x18) doff :le) (mem-write 32 (+ info #x1C) dn :le) (mem-write 32 (+ info #x28) n :le)
               (n2-info-units info (floor sfb units) fs units sfb (* fs units) fs)
               (mem-write 32 (+ info #x44) 1 :le)
               (mem-write 64 (+ info #x48) doff :le) (mem-write 64 (+ info #x50) dn :le)
               (mem-write 32 (+ info #x5C) (mem-read 32 (+ fact 8) :le) :le) (mem-write 32 (+ info #x60) n :le)
               (let ((lp (n2-smpl-loop smpl smpln)))
                 (when (and (/= lp 0) (>= (ash lp -32) fs))
                   (n2-info-loop info (- (ash lp -32) fs) (wrap 32 (- (logand lp #xFFFFFFFF) fs)))))
               0)))))
(defun n2-parse (d size info)
  (declare (type u64 d size info))
  (n2-zero info 232)
  (cond ((= d 0) +n2-wf-data+)
        ((and (>= size 4) (= (mem-read 32 d :le) #x70474156)) (n2-parse-vag d size info))
        (t (n2-parse-riff d size info))))

(defhle "libSceNgs2" "sceNgs2ParseWaveformData" :ret :i32 :args ((d :addr) (size :usize) (info :addr))
  (if (= info 0) +n2-out-address+ (n2-parse d size info)))
;; (path offset info): the file read from OFFSET, its first MiB (a scratch buffer kept), parsed;
;; the blocks' offsets from the file's start
(declaim (type u64 *n2-file-buf*))
(defparameter *n2-file-buf* 0)
(defhle "libSceNgs2" "sceNgs2ParseWaveformFile" :ret :u64 :args ((path :u64) (off :u64) (info :u64))
  (if (= info 0)
      +n2-out-address+
      (let ((fd (if (= path 0) -1 (file-open path 0))))
        (n2-zero info 232)
        (if (< fd 0)
            +n2-wf-data+                                                    ; *unverified*: no file
            (let* ((len (fd-size fd)) (size (if (> len (wrap 32 off)) (- len (wrap 32 off)) 0)))
              (when (= *n2-file-buf* 0) (setq *n2-file-buf* (kmem-alloc #x100000 16)))
              (n2-zero *n2-file-buf* (min size #x100000))
              (file-read fd *n2-file-buf* (min size #x100000) (wrap 32 off))
              (fd-close fd)
              (let ((r (n2-parse *n2-file-buf* size info)))
                (dotimes (k (mem-read 32 (+ info #x44) :le))
                  (let ((b (+ info #x48 (* 40 k)))) (mem-write 64 b (+ (mem-read 64 b :le) (wrap 32 off)) :le)))
                r))))))

;;; ---- panning ------------------------------------------------------------------------------------------
;;; Ngs2PanWork (40 bytes): speaker angles f32[8], the unit angle #x20 (360 or 2 pi), speakers #x24
;;; (2, 4, 5 or 7; by default L R at 270 90 degrees, then C 0, the surrounds 250 110, the backs 210
;;; 150). Ngs2PanParam (16 bytes): angle, distance, front level, LFE level. A source is panned with
;;; equal power between the two neighbouring speakers around its angle (my own law; its distance and
;;; LFE level not applied); the matrix a speaker's levels for each parameter in turn, the speakers
;;; by their order (*unverified*).

(defun n2-f (p) (declare (type u64 p)) (float (bits-f32 (mem-read 32 p :le)) 1d0))
(defun n2-wf (p x) (declare (type u64 p) (type double-float x)) (mem-write 32 p (f32-bits (float x 1.0)) :le) nil)
(defun n2-frac (x)
  "X less the integer below it: 0..1 (by the IEEE remainder)"
  (declare (type double-float x))
  (let ((r (bits-f64 (frem :f64 (f64-bits x) (f64-bits 1d0))))) (if (< r 0d0) (+ r 1d0) r)))
(defun n2-turns (a unit)
  "angle A in UNIT as turns, 0..1"
  (declare (type double-float a unit))
  (n2-frac (/ a unit)))
(defun n2-pan-default (n i)
  (declare (type u64 n i))
  (case n
    (2 (if (= i 0) 270d0 90d0))
    (4 (case i (0 320d0) (1 40d0) (2 250d0) (otherwise 110d0)))
    (otherwise (case i (0 320d0) (1 40d0) (2 0d0) (3 250d0) (4 110d0) (5 210d0) (otherwise 150d0)))))

(defhle "libSceNgs2" "sceNgs2PanInit" :ret :i32 :args ((work :addr) (angles :addr) (unit-angle :f32) (n :u32))
  (let ((ubits (logand (hle-xmm 0) #xFFFFFFFF)) (n (wrap 32 n)) (r 0))
    (cond ((= work 0) +n2-out-address+)
          ((and (/= ubits #x43B40000) (/= ubits #x40C90FDB)) #x804A8450)
          ((not (or (= n 2) (= n 4) (= n 5) (= n 7))) #x804A8451)
          (t (let ((unit (float (bits-f32 ubits) 1d0)))
               (dotimes (i n)
                 (let ((a (if (= angles 0) (* (/ (n2-pan-default n i) 360d0) unit) (n2-f (+ angles (* 4 i))))))
                   (when (= (logand (f32-bits (float a 1.0)) #x7F800000) #x7F800000) (setq r #x804A8451))
                   (when (= r 0)
                     (dotimes (j i)
                       (when (= (n2-turns a unit) (n2-turns (n2-f (+ (if (= angles 0) work angles) (* 4 j))) unit))
                         (setq r #x804A8451))))
                   (when (and (= r 0) (= angles 0)) (n2-wf (+ work (* 4 i)) a))))
               (when (= r 0)
                 (when (/= angles 0) (dotimes (i n) (mem-write 32 (+ work (* 4 i)) (mem-read 32 (+ angles (* 4 i)) :le) :le)))
                 (dotimes (i (- 8 n)) (mem-write 32 (+ work (* 4 (+ n i))) 0 :le))
                 (mem-write 32 (+ work #x20) ubits :le) (mem-write 32 (+ work #x24) n :le))
               r)))))

;; the gains of a source at turns A (level L) on the speakers at turns *n2-spk* (N of them): into
;; *n2-gain*
(declaim (type (simple-array double-float (8)) *n2-gain* *n2-spk*))
(defparameter *n2-gain* (make-array 8 :element-type 'double-float :initial-element 0d0))
(defparameter *n2-spk* (make-array 8 :element-type 'double-float :initial-element 0d0))
(defun n2-pan-gains (n a l)
  (declare (type u64 n) (type double-float a l))
  (let ((bi 0) (bj 0) (bspan 2d0) (boff 0d0))
    (dotimes (k 8) (setf (aref *n2-gain* k) 0d0))
    (dotimes (i n)
      (dotimes (j n)
        (when (/= i j)
          (let* ((si (aref *n2-spk* i)) (sj (aref *n2-spk* j))
                 (span (n2-frac (- sj si))) (off (n2-frac (- a si))))
            (when (and (<= off span) (> span 0d0) (< span bspan)) (setq bi i bj j bspan span boff off))))))
    (when (and (< bspan 2d0) (> n 1))
      (let ((tt (/ boff bspan)))
        (setf (aref *n2-gain* bi) (* l (cos (* tt +n2-pi+ 0.5d0))) (aref *n2-gain* bj) (* l (sin (* tt +n2-pi+ 0.5d0))))))
    nil))
;; (work params count format matrix): format 0 stereo, else its channels (at most 8)
(defhle "libSceNgs2" "sceNgs2PanGetVolumeMatrix" :ret :i32 :args ((work :addr) (params :addr) (n :u32) (fmt :u32) (out :addr))
  (let* ((n (wrap 32 n)) (fmt (wrap 32 fmt)) (ch (if (= fmt 0) 2 (min fmt 8))))
    (cond ((and (= out 0) (/= n 0)) +n2-out-address+)
          ((or (= work 0) (= params 0)) +n2-out-address+)                  ; *unverified*
          (t (dotimes (i 8) (setf (aref *n2-spk* i) (n2-turns (n2-f (+ work (* 4 i))) (n2-f (+ work #x20)))))
             (dotimes (p n)
               (let ((q (+ params (* 16 p))))
                 (n2-pan-gains (min 8 (mem-read 32 (+ work #x24) :le)) (n2-turns (n2-f q) (n2-f (+ work #x20))) (n2-f (+ q 8)))
                 (dotimes (c ch) (n2-wf (+ out (* 4 (+ (* c n) p))) (aref *n2-gain* c)))))
             0))))

;;; ---- geometry -----------------------------------------------------------------------------------------
;;; Ngs2GeomListenerParam (60 bytes): position, front, up, velocity (f32 x y z each), sound speed #x30
;;; (defaults front 0 0 -1, up 0 1 0, 340.29 m/s). Ngs2GeomListenerWork (96 bytes): a 4x4 matrix whose
;;; rows are right, up, front and the position, velocity #x40, sound speed #x4C, handedness #x50 (the
;;; flags' bit 0: left-handed, front 0 0 1 by default). Ngs2GeomSourceParam (108 bytes): position,
;;; velocity, direction #x18 (0 0 1), cone #x24 (inner level 1, angle 360, outer level 1, angle 360),
;;; rolloff #x34 (model 0, max distance 1e6, factor 1, reference 1), doppler factor #x44 (1), front
;;; #x48 and LFE level (1), max #x50 (1) and min level, radius, speakers #x5C (2), matrix format #x60
;;; (2). Ngs2GeomAttribute (308 bytes): pitch ratio, levels f32[64] #x4, the source's position
;;; relative to the listener #x104 and its level #x110.
;;; Apply (my own model): the source in the listener's axes; an inverse-distance roll-off clamped at
;;; the reference and the max distance (the rolloff model, the cone and the radius not applied); the
;;; level between min and max, panned with equal power on the front speakers (L R at channels 0 and 1);
;;; the pitch a Doppler ratio (c + v_listener.u) / (c + v_source.u), u from the listener to the source.

(defhle "libSceNgs2" "sceNgs2GeomResetListenerParam" :ret :i32 :args ((p :addr))
  (if (= p 0)
      +n2-out-address+
      (progn (n2-zero p 60) (n2-wf (+ p 20) -1d0) (n2-wf (+ p 28) 1d0) (n2-wf (+ p #x30) 340.29d0) 0)))
(defhle "libSceNgs2" "sceNgs2GeomResetSourceParam" :ret :i32 :args ((p :addr))
  (if (= p 0)
      +n2-out-address+
      (progn (n2-zero p 108)
             (n2-wf (+ p #x20) 1d0) (n2-wf (+ p #x24) 1d0) (n2-wf (+ p #x28) 360d0) (n2-wf (+ p #x2C) 1d0) (n2-wf (+ p #x30) 360d0)
             (n2-wf (+ p #x38) 1000000d0) (n2-wf (+ p #x3C) 1d0) (n2-wf (+ p #x40) 1d0) (n2-wf (+ p #x44) 1d0)
             (n2-wf (+ p #x48) 1d0) (n2-wf (+ p #x4C) 1d0) (n2-wf (+ p #x50) 1d0)
             (mem-write 32 (+ p #x5C) 2 :le) (mem-write 32 (+ p #x60) 2 :le)
             0)))

(declaim (type (simple-array double-float (12)) *n2-vec*))
(defparameter *n2-vec* (make-array 12 :element-type 'double-float :initial-element 0d0))
(defun n2-unit (i dx dy dz)
  "vector I (of *n2-vec*, 3 floats at 3I) normalised; DX DY DZ when it is 0"
  (declare (type u64 i) (type double-float dx dy dz))
  (let* ((b (* 3 i)) (x (aref *n2-vec* b)) (y (aref *n2-vec* (+ b 1))) (z (aref *n2-vec* (+ b 2)))
         (len (sqrt (+ (* x x) (* y y) (* z z)))))
    (if (or (not (> len 0d0)) (> len 1d300))
        (setf (aref *n2-vec* b) dx (aref *n2-vec* (+ b 1)) dy (aref *n2-vec* (+ b 2)) dz)
        (setf (aref *n2-vec* b) (/ x len) (aref *n2-vec* (+ b 1)) (/ y len) (aref *n2-vec* (+ b 2)) (/ z len)))
    nil))
(defun n2-cross (dst a b)
  "vector DST = A x B (of *n2-vec*)"
  (declare (type u64 dst a b))
  (let ((ax (aref *n2-vec* (* 3 a))) (ay (aref *n2-vec* (+ 1 (* 3 a)))) (az (aref *n2-vec* (+ 2 (* 3 a))))
        (bx (aref *n2-vec* (* 3 b))) (by (aref *n2-vec* (+ 1 (* 3 b)))) (bz (aref *n2-vec* (+ 2 (* 3 b)))))
    (setf (aref *n2-vec* (* 3 dst)) (- (* ay bz) (* az by)) (aref *n2-vec* (+ 1 (* 3 dst))) (- (* az bx) (* ax bz))
          (aref *n2-vec* (+ 2 (* 3 dst))) (- (* ax by) (* ay bx)))
    nil))
(defun n2-vec-load (i p)
  (declare (type u64 i p))
  (dotimes (k 3) (setf (aref *n2-vec* (+ (* 3 i) k)) (n2-f (+ p (* 4 k)))))
  nil)

;; (param work flags): vectors 0 front, 1 up, 2 right, 3 up'
(defhle "libSceNgs2" "sceNgs2GeomCalcListener" :ret :i32 :args ((p :addr) (w :addr) (flags :u32))
  (if (or (= p 0) (= w 0))
      +n2-out-address+
      (let ((lh (logand flags 1)))
        (n2-zero w 96)
        (n2-vec-load 0 (+ p 12)) (n2-vec-load 1 (+ p 24))
        (n2-unit 0 0d0 0d0 (if (= lh 1) 1d0 -1d0))
        (if (= lh 1) (n2-cross 2 1 0) (n2-cross 2 0 1))
        (n2-unit 2 1d0 0d0 0d0)
        (if (= lh 1) (n2-cross 3 0 2) (n2-cross 3 2 0))
        (dotimes (k 3)
          (n2-wf (+ w (* 4 k)) (aref *n2-vec* (+ 6 k))) (n2-wf (+ w 16 (* 4 k)) (aref *n2-vec* (+ 9 k)))
          (n2-wf (+ w 32 (* 4 k)) (aref *n2-vec* k))
          (mem-write 32 (+ w 48 (* 4 k)) (mem-read 32 (+ p (* 4 k)) :le) :le)
          (mem-write 32 (+ w #x40 (* 4 k)) (mem-read 32 (+ p 36 (* 4 k)) :le) :le))
        (n2-wf (+ w #x4C) (if (> (n2-f (+ p #x30)) 0d0) (n2-f (+ p #x30)) 340.29d0))
        (mem-write 32 (+ w #x50) lh :le)
        0)))

(defhle "libSceNgs2" "sceNgs2GeomApply" :ret :i32 :args ((w :addr) (s :addr) (a :addr) (flags :u32))
  (if (or (= w 0) (= s 0) (= a 0))
      +n2-out-address+
      (let* ((rx (- (n2-f s) (n2-f (+ w 48)))) (ry (- (n2-f (+ s 4)) (n2-f (+ w 52)))) (rz (- (n2-f (+ s 8)) (n2-f (+ w 56))))
             (x (+ (* rx (n2-f w)) (* ry (n2-f (+ w 4))) (* rz (n2-f (+ w 8)))))
             (y (+ (* rx (n2-f (+ w 16))) (* ry (n2-f (+ w 20))) (* rz (n2-f (+ w 24)))))
             (z (+ (* rx (n2-f (+ w 32))) (* ry (n2-f (+ w 36))) (* rz (n2-f (+ w 40)))))
             (d (sqrt (+ (* rx rx) (* ry ry) (* rz rz))))
             (ref (max 1d-6 (n2-f (+ s #x40)))) (dd (min (max d ref) (max ref (n2-f (+ s #x38)))))
             (roll (/ ref (+ ref (* (max 0d0 (n2-f (+ s #x3C))) (- dd ref)))))
             (level (min (n2-f (+ s #x50)) (max (n2-f (+ s #x54)) (* roll (n2-f (+ s #x48))))))
             (c (n2-f (+ w #x4C))) (df (n2-f (+ s #x44)))
             (vl (if (> d 0d0) (/ (+ (* rx (n2-f (+ w #x40))) (* ry (n2-f (+ w #x44))) (* rz (n2-f (+ w #x48)))) d) 0d0))
             (vs (if (> d 0d0) (/ (+ (* rx (n2-f (+ s 12))) (* ry (n2-f (+ s 16))) (* rz (n2-f (+ s 20)))) d) 0d0))
             (den (+ c (* df vs))) (pitch (if (and (> c 0d0) (> den 0d0) (> (+ c (* df vl)) 0d0)) (/ (+ c (* df vl)) den) 1d0)))
        (setf (aref *n2-spk* 0) 0.75d0 (aref *n2-spk* 1) 0.25d0)
        (n2-zero a 308)
        (n2-wf a pitch)
        ;; azimuth clockwise from the front, x to the right
        (n2-pan-gains 2 (n2-turns (* (/ (if (and (= x 0d0) (= z 0d0)) 0d0 (atan x z)) (* 2d0 +n2-pi+)) 360d0) 360d0) level)
        (n2-wf (+ a 4) (aref *n2-gain* 0)) (n2-wf (+ a 8) (aref *n2-gain* 1))
        (n2-wf (+ a #x104) x) (n2-wf (+ a #x108) y) (n2-wf (+ a #x10C) z) (n2-wf (+ a #x110) level)
        0)))

;;; ---- FFT ----------------------------------------------------------------------------------------------
;;; sceNgs2FftInit (work size log2-points flags *handle): 8..12 (256..4096 points), the work at least
;;; 32 bytes a twiddle (points / 4, half that with flags bit 1, a real transform) and 64: a header
;;; {table, second table, log2 points #x10, flags #x14} and the table (cos, sin of -2 pi k / points)
;;; at work + #x57 rounded down to 64; the handle the work. Errors -1. sceNgs2FftProcess (handle in
;;; out work unused mode): mode bit 0 forward, bit 3 scaled by 1 / points. A complex transform takes
;;; and gives points (re, im) pairs (*unverified*: [ANYPS5] copies the work); a real one forward
;;; gives (re, im) of bins 0..points/2-1, bin 0's im the Nyquist bin's re, and back again; mode bit 2
;;; (an internal order) taken as that order (*unverified*). An iterative radix-2 transform of mine.

(declaim (type (simple-array double-float (4096)) *n2-fr* *n2-fi*))
(defparameter *n2-fr* (make-array 4096 :element-type 'double-float :initial-element 0d0))
(defparameter *n2-fi* (make-array 4096 :element-type 'double-float :initial-element 0d0))
(defun n2-fft (lg inverse)
  "*n2-fr* + i *n2-fi*, 2^LG points, transformed in place (INVERSE 1: e^+i, unscaled)"
  (declare (type u64 lg inverse))
  (let ((n (ash 1 lg)) (j 0))
    (dotimes (i n)
      (when (< i j)
        (rotatef (aref *n2-fr* i) (aref *n2-fr* j)) (rotatef (aref *n2-fi* i) (aref *n2-fi* j)))
      (let ((m (ash n -1)))
        (loop while (and (>= m 1) (/= (logand j m) 0)) do (setq j (logxor j m) m (ash m -1)))
        (setq j (logior j m))))
    (let ((len 2))
      (loop while (<= len n)
            do (let ((ang (/ (* (if (= inverse 1) 2d0 -2d0) +n2-pi+) (float len 1d0))) (half (ash len -1)))
                 (dotimes (blk (floor n len))
                       (let ((s (* blk len))) (dotimes (k half)
                            (let* ((wr (cos (* ang k))) (wi (sin (* ang k)))
                                   (a (+ s k)) (b (+ s k half))
                                   (xr (- (* wr (aref *n2-fr* b)) (* wi (aref *n2-fi* b))))
                                   (xi (+ (* wr (aref *n2-fi* b)) (* wi (aref *n2-fr* b)))))
                              (setf (aref *n2-fr* b) (- (aref *n2-fr* a) xr) (aref *n2-fi* b) (- (aref *n2-fi* a) xi)
                                    (aref *n2-fr* a) (+ (aref *n2-fr* a) xr) (aref *n2-fi* a) (+ (aref *n2-fi* a) xi))))))
                 (setq len (* len 2)))))
    nil))

(defhle "libSceNgs2" "sceNgs2FftInit" :ret :i32 :args ((work :addr) (size :usize) (lg :i32) (flags :u32) (out :addr))
  (let* ((lg (sext 32 (wrap 32 lg))) (count (if (and (>= lg 8) (<= lg 12)) (ash 1 (- lg 2)) 0))
         (count (if (/= (logand flags 2) 0) (ash count -1) count)))
    (cond ((or (= count 0) (= work 0) (= out 0)) #xFFFFFFFF)
          ((< size (+ 64 (* 32 count))) #xFFFFFFFF)
          (t (let* ((need (+ 64 (* 32 count))) (table (logand (+ work #x57) #xFFFFFFFFFFFFFFC0)) (n (ash 1 lg))
                    (floats (floor (- need (- table work)) 4)))
               (n2-zero work need)
               (mem-write 64 work table :le)
               (mem-write 64 (+ work 8) (+ table (if (/= (logand flags 2) 0) (* 16 count) 0)) :le)
               (mem-write 32 (+ work #x10) lg :le) (mem-write 32 (+ work #x14) (wrap 32 flags) :le)
               (dotimes (k (floor floats 2))
                 (let ((ang (/ (* -2d0 +n2-pi+ k) (float n 1d0))))
                   (n2-wf (+ table (* 8 k)) (cos ang)) (n2-wf (+ table (* 8 k) 4) (sin ang))))
               (mem-write 64 out work :le)
               0)))))
(defhle "libSceNgs2" "sceNgs2FftProcess" :ret :i32 :args ((h :addr) (in :addr) (out :addr) (work :addr) (unused :u64) (mode :u32))
  (if (or (= h 0) (= in 0) (= out 0))
      #xFFFFFFFF
      (let* ((lg (mem-read 32 (+ h #x10) :le)) (flags (mem-read 32 (+ h #x14) :le)))
        (if (or (< lg 8) (> lg 12))
            #xFFFFFFFF
            (let* ((n (ash 1 lg)) (half (ash n -1)) (scale (if (/= (logand mode 8) 0) (/ 1d0 (float n 1d0)) 1d0))
                   (fwd (logand mode 1)))
              (cond ((= (logand flags 2) 0)
                     (dotimes (i n) (setf (aref *n2-fr* i) (n2-f (+ in (* 8 i))) (aref *n2-fi* i) (n2-f (+ in (* 8 i) 4))))
                     (n2-fft lg (- 1 fwd))
                     (dotimes (i n) (n2-wf (+ out (* 8 i)) (* scale (aref *n2-fr* i))) (n2-wf (+ out (* 8 i) 4) (* scale (aref *n2-fi* i)))))
                    ((= fwd 1)
                     (dotimes (i n) (setf (aref *n2-fr* i) (n2-f (+ in (* 4 i))) (aref *n2-fi* i) 0d0))
                     (n2-fft lg 0)
                     (n2-wf out (* scale (aref *n2-fr* 0))) (n2-wf (+ out 4) (* scale (aref *n2-fr* half)))
                     (dotimes (k0 (- half 1))
                       (let ((k (+ k0 1))) (n2-wf (+ out (* 8 k)) (* scale (aref *n2-fr* k))) (n2-wf (+ out (* 8 k) 4) (* scale (aref *n2-fi* k))))))
                    (t
                     (setf (aref *n2-fr* 0) (n2-f in) (aref *n2-fi* 0) 0d0 (aref *n2-fr* half) (n2-f (+ in 4)) (aref *n2-fi* half) 0d0)
                     (dotimes (k0 (- half 1))
                       (let* ((k (+ k0 1)) (re (n2-f (+ in (* 8 k)))) (im (n2-f (+ in (* 8 k) 4))))
                                (setf (aref *n2-fr* k) re (aref *n2-fi* k) im (aref *n2-fr* (- n k)) re (aref *n2-fi* (- n k)) (- im))))
                     (n2-fft lg 1)
                     (dotimes (i n) (n2-wf (+ out (* 4 i)) (* scale (aref *n2-fr* i))))))
              0)))))

;;; ---- modules ------------------------------------------------------------------------------------------
;;; A module array (guest): flag byte #x8, item bytes #xC, first item #x10 (when the flag is 0),
;;; count #x14 (#x18 when the flag is set), items from #x20. A module queue (#x58 bytes): two rings
;;; {items, _, count #x10, first #x18} at 8 and #x28, the ring in use #x4C, item bytes #x50, ring
;;; length #x54 (its lock word at #x48 not taken: guest threads do not run beside an HLE call).
;;; Both give the count, the first MAX items copied. No custom module is kept: a custom rack has none.

(defhle "libSceNgs2" "sceNgs2ModuleArrayEnumItems" :ret :i32 :args ((arr :addr) (out :addr) (max :u32))
  (if (= arr 0)
      0
      (let* ((flag (mem-read 8 (+ arr 8))) (isz (mem-read 32 (+ arr #xC) :le))
             (count (mem-read 32 (+ arr (if (/= flag 0) #x18 #x14)) :le)) (k (min count (wrap 32 max))))
        (when (and (> k 0) (/= out 0) (> isz 0))
          (n2-copy out (+ arr #x20 (if (= flag 0) (* isz (mem-read 32 (+ arr #x10) :le)) 0)) (* k isz)))
        count)))
(defhle "libSceNgs2" "sceNgs2ModuleQueueEnumItems" :ret :i32 :args ((q :addr) (out :addr) (max :u32))
  (if (= q 0)
      0
      (let ((ring (mem-read 8 (+ q #x4C))))
        (if (> ring 1)
            0
            (let* ((rec (+ q 8 (* 32 ring))) (items (mem-read 64 rec :le)) (count (mem-read 64 (+ rec #x10) :le))
                   (first (mem-read 64 (+ rec #x18) :le)) (isz (mem-read 32 (+ q #x50) :le)) (rlen (mem-read 32 (+ q #x54) :le)))
              (when (and (/= count 0) (/= (wrap 32 max) 0) (/= items 0) (/= isz 0) (/= rlen 0) (/= out 0))
                (dotimes (i (min count (wrap 32 max)))
                  (n2-copy (+ out (* i isz)) (+ items (* isz (mod (+ (mod first rlen) i) rlen))) isz)))
              (wrap 32 count))))))
(defhle "libSceNgs2" "sceNgs2CustomRackGetModuleInfo" :ret :u64 :args ((h :u64) (i :u64) (info :u64) (size :u64))
  (cond ((= info 0) +n2-out-address+)
        ((= (n2-rack h) +n2-racks+) +n2-rack-handle+)
        (t #x804A8256)))                                                    ; RACK_MODULE_INDEX: no modules kept

;;; ---- streams: none here (a stream's data would be decoded into a voice); their option kept ------------
;;; Ngs2StreamOption (#x88 bytes): size, name[64], flags #x48, blocks #x4C (4), buffer sizes #x50
;;; (#x100), #x58 (#x10), #x60 (#x10000), default parameter #x68 (0.5).
(defhle "libSceNgs2" "sceNgs2StreamResetOption" :ret :i32 :args ((o :addr))
  (if (= o 0)
      +n2-out-address+
      (progn (n2-zero o #x88) (mem-write 64 o #x88 :le) (mem-write 32 (+ o #x4C) 4 :le) (mem-write 32 (+ o #x50) #x100 :le)
             (mem-write 32 (+ o #x58) #x10 :le) (mem-write 32 (+ o #x60) #x10000 :le) (n2-wf (+ o #x68) 0.5d0)
             0)))
;; an option's checks: 1..32 blocks, the buffer sizes not 0 (3, 1, 2: #x804A8402..04), its size #x88;
;; its buffer: #x368, two block tables of 40 a block, buffers 3, 2, 1 and 1 again, each to 8 bytes (16
;; more each with flags bit 31), and 8
(defun n2-stream-check (o)
  (declare (type u64 o))
  (cond ((= o 0) 0)
        ((or (< (mem-read 32 (+ o #x4C) :le) 1) (> (mem-read 32 (+ o #x4C) :le) 32)) +n2-num-blocks+)
        ((= (mem-read 32 (+ o #x60) :le) 0) #x804A8402)
        ((= (mem-read 32 (+ o #x50) :le) 0) #x804A8403)
        ((= (mem-read 32 (+ o #x58) :le) 0) #x804A8404)
        ((/= (mem-read 64 o :le) #x88) +n2-option-size+)
        (t 0)))
(defun n2-a8 (x g) (declare (type u64 x g)) (logand (+ x g 7) #xFFFFFFFFFFFFFFF8))
(defun n2-stream-size (o)
  (declare (type u64 o))
  (let* ((g (if (and (/= o 0) (logbitp 31 (mem-read 32 (+ o #x48) :le))) 16 0))
         (n (if (= o 0) 4 (mem-read 32 (+ o #x4C) :le)))
         (b1 (if (= o 0) #x100 (mem-read 32 (+ o #x50) :le))) (b2 (if (= o 0) #x10 (mem-read 32 (+ o #x58) :le)))
         (b3 (if (= o 0) #x10000 (mem-read 32 (+ o #x60) :le))))
    (+ (n2-a8 #x368 g) (* 2 (n2-a8 (* 40 n) g)) (n2-a8 b3 g) (n2-a8 b2 g) (* 2 (n2-a8 b1 g)) 8)))
(defhle "libSceNgs2" "sceNgs2StreamQueryBufferSize" :ret :i32 :args ((o :addr) (info :addr))
  (if (= info 0)
      +n2-out-address+
      (progn (n2-zero info 56)
             (let ((r (n2-stream-check o)))
               (when (= r 0) (mem-write 64 (+ info 8) (n2-stream-size o) :le))
               r))))

;; streams: their handles (the buffers); no data of theirs is played
(defn2-table 16 u64 *n2t-h*)
(defun n2-stream (h)
  (declare (type u64 h))
  (let ((s 16)) (dotimes (i 16) (when (and (/= h 0) (= (aref *n2t-h* i) h)) (setq s i))) s))
(defun n2-stream-make (sysh buf out)
  (declare (type u64 sysh buf out))
  (let ((s (n2-stream 0)))
    (dotimes (i 16) (when (and (= s 16) (= (aref *n2t-h* i) 0)) (setq s i)))
    (cond ((= (n2-sys sysh) +n2-systems+) +n2-system-handle+)
          ((= s 16) +n2-buffer-info+)                                          ; *unverified*: no more streams
          (t (setf (aref *n2t-h* s) buf) (mem-write 64 out buf :le) 0))))
(defhle "libSceNgs2" "sceNgs2StreamCreate" :ret :i32 :args ((sysh :u64) (o :addr) (info :addr) (out :addr))
  (cond ((or (= info 0) (= (mem-read 64 info :le) 0)) +n2-buffer-info+)
        ((= out 0) +n2-out-address+)
        ((/= (n2-stream-check o) 0) (n2-stream-check o))
        ((< (mem-read 64 (+ info 8) :le) (n2-stream-size o)) #x804A8021)
        (t (n2-stream-make sysh (mem-read 64 info :le) out))))
(defhle "libSceNgs2" "sceNgs2StreamCreateWithAllocator" :ret :i32 :args ((sysh :u64) (o :addr) (alloc :addr) (out :addr))
  (cond ((or (= alloc 0) (= (mem-read 64 alloc :le) 0)) +n2-buffer-allocator+)
        ((= out 0) +n2-out-address+)
        ((/= (n2-stream-check o) 0) (n2-stream-check o))
        ((= (n2-sys sysh) +n2-systems+) +n2-system-handle+)
        (t (n2-stream-make sysh (kmem-alloc (n2-stream-size o) 16) out))))
;; (stream id info size): #xF24001 (8 bytes), #xF24002 (#x30), #xF24003 (4), #xF24004 (8), #xF24005
;; (#xE8 at least): their contents not known, written 0
(defhle "libSceNgs2" "sceNgs2StreamQueryInfo" :ret :i32 :args ((h :u64) (id :u32) (info :addr) (size :usize))
  (let* ((q (logand id #xFFFFFF))
         (need (case q (#xF24001 8) (#xF24002 #x30) (#xF24003 4) (#xF24004 8) (#xF24005 #xE8) (otherwise 0))))
    (cond ((= (n2-stream h) 16) +n2-stream-handle+)
          ((= need 0) #x804A8031)
          ((if (= q #xF24002) (/= size need) (< size need)) +n2-out-size+)
          ((= info 0) +n2-out-address+)
          (t (n2-zero info need) 0))))
;; (stream commands count): records {id, flags, type, count, value}: #xF20000 and #xF20004 taken;
;; #xF20001 a pointer to 3 pointers (the first not 0; the third not 0, else #x804A8203); #xF20002 a
;; state (1, 2, 16 or 32; else #x804A8400); #xF20003 a block pointer (not 0: #x804A8055); others
;; #x804A8401. Checked, not applied
(defhle "libSceNgs2" "sceNgs2StreamRunCommands" :ret :i32 :args ((h :u64) (cmds :addr) (n :usize))
  (cond ((= (n2-stream h) 16) +n2-stream-handle+)
        ((and (= cmds 0) (/= n 0)) #x804A8030)
        (t (let ((r 0))
             (dotimes (i n)
               (when (= r 0)
                 (let* ((c (+ cmds (* 16 i))) (id (logand (mem-read 32 c :le) #xFFFFFF)) (v (mem-read 64 (+ c 8) :le)))
                   (setq r (case id
                             ((#xF20000 #xF20004) 0)
                             (#xF20001 (cond ((or (= v 0) (= (mem-read 64 v :le) 0)) #x804A8030)
                                             ((= (mem-read 64 (+ v 16) :le) 0) #x804A8203)
                                             (t 0)))
                             (#xF20002 (let ((s (logand v #xFFFFFFFF))) (if (or (= s 1) (= s 2) (= s 16) (= s 32)) 0 #x804A8400)))
                             (#xF20003 (if (= v 0) #x804A8055 0))
                             (otherwise #x804A8401))))))
             r))))

;;; ---- remaining NGS2 module, stream, user waveform and FFT size query exports ---------------------
(defhle "libSceNgs2" "sceNgs2ModuleEnumConfigs" :ret :i32 :args ((out :addr) (max :u32))
  (if (and (/= (wrap 32 max) 0) (= out 0)) +n2-out-address+ 0))

(defhle "libSceNgs2" "sceNgs2StreamDestroy" :ret :i32 :args ((stream-handle :u64) (buffer-info :addr))
  (let ((s (n2-stream stream-handle)))
    (if (= s 16)
        +n2-stream-handle+
        (progn (when (/= buffer-info 0)
                 (n2-zero buffer-info 64)
                 (mem-write 64 buffer-info stream-handle :le))
               (setf (aref *n2t-h* s) 0)
               0))))

(defhle "libSceNgs2" "sceNgs2ParseWaveformUser" :ret :i32 :args ((handler :u64) (user-data :u64) (out-info :addr))
  (cond ((= out-info 0) +n2-out-address+)
        ((= handler 0) (n2-zero out-info 232) +n2-wf-data+)
        (t (n2-zero out-info 232) +n2-wf-unknown+)))

(defhle "libSceNgs2" "sceNgs2FftQuerySize" :ret :i32 :args ((length :u32) (flags :u32) (size :addr))
  (let* ((lg (wrap 32 length))
         (count (if (and (>= lg 8) (<= lg 12)) (ash 1 (- lg 2)) 0))
         (count (if (/= (logand flags 2) 0) (ash count -1) count)))
    (cond ((= size 0) +n2-out-address+)
          ((= count 0) +n2-out-size+)
          (t (mem-write 64 size (+ 64 (* 32 count)) :le) 0))))
