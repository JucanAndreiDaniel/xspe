;;;; aprop.lisp - libSceAudioPropagation: systems, rooms, portals, materials, sources and their paths.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The library traces sound from sources through rooms and portals to the listener and renders it.
;;;; Here no sound propagates: the objects are kept with their handles, attributes and checks, a
;;;; source's 36 paths are invalid until the game sets them (their point counts kept), rays are none,
;;;; and a render writes silence. A system's handle is its CPU memory (the bytes "APSYSTEM" first);
;;;; the other objects' handles count from 1, as [ANYPS5] gives them.
;;;;
;;;; Facts from [ANYPS5] core/libs/prx/libSceAudioPropagation (AudioPropagation.hpp: the error codes,
;;;; the structures' ids, sizes and layouts; Export.cpp: the options' checks and the memory's size,
;;;; the objects' checks, a source's default info and its attributes' places, the attributes' reset
;;;; values, the paths' and renders' checks, the report handlers' codes) and [KYTYPS5]
;;;; src/libs/libAudio.cpp (rays none: a count of 0). A failed check [ANYPS5] throws on answers
;;;; INVALID_ARGUMENT here (*unverified*). No code taken.

(in-package :os.orbis)

(defconstant +ap-arg+ #x8A700001)
(defconstant +ap-handle+ #x8A700002)
(defconstant +ap-null+ #x8A700003)
(defconstant +ap-full+ #x8A700006)
(defconstant +ap-desc+ #x8A700007)
(defconstant +ap-systems+ 64)
(defconstant +ap-objects+ 8192)
(defconstant +ap-sources+ 512)
;; kinds
(defconstant +ap-room+ 1)
(defconstant +ap-portal+ 2)
(defconstant +ap-source+ 3)
(defconstant +ap-path+ 4)
(defconstant +ap-material+ 5)

(defmacro defap-table (n type &rest names)
  `(progn (declaim (type (simple-array ,type (,n)) ,@names))
          ,@(loop for s in names collect `(defparameter ,s (make-array ,n :element-type ',type :initial-element 0)))))
;; systems (by index): handle, memory size; frame samples, max sources, materials, paths a source,
;; speed (f32 bits), lock depth
(defap-table 64 u64 *aps-h* *aps-size*)
(defap-table 64 u32 *aps-frame* *aps-src* *aps-mat* *aps-paths* *aps-speed* *aps-lock*)
;; objects: handle (0 free), kind, system index, parent source's slot (paths), path slot, point count
(defap-table 8192 u64 *apo-h*)
(defap-table 8192 u32 *apo-kind* *apo-sys* *apo-parent* *apo-slot* *apo-points*)
;; sources (by slot): object index, info (SourceInfo, 80 bytes as 20 words)
(defap-table 512 u32 *apr-obj*)
(defap-table 10240 u32 *apr-info*)
(declaim (type u64 *ap-next*))
(defparameter *ap-next* 1)

(defun ap-sys (h)
  "a live system's index, 64 when none"
  (declare (type u64 h))
  (let ((s +ap-systems+))
    (dotimes (i +ap-systems+) (when (and (/= h 0) (= (aref *aps-h* i) h)) (setq s i)))
    (if (and (< s +ap-systems+) (/= (mem-read 64 h :le) #x4D45545359535041)) +ap-systems+ s)))
(defun ap-obj (h kind)
  "object H of KIND (0 any) of a live system -> its index, 8192 when none"
  (declare (type u64 h kind))
  (let ((o +ap-objects+))
    (dotimes (i +ap-objects+) (when (and (/= h 0) (= (aref *apo-h* i) h)) (setq o i)))
    (if (and (< o +ap-objects+) (or (and (/= kind 0) (/= (aref *apo-kind* o) kind))
                                    (= (ap-sys (aref *aps-h* (aref *apo-sys* o))) +ap-systems+)))
        +ap-objects+
        o)))
(defun ap-desc-p (p id size)
  "a descriptor {u32 id, u64 size #x8} at P of ID and SIZE"
  (declare (type u64 p id size))
  (and (/= p 0) (= (mem-read 32 p :le) id) (= (mem-read 64 (+ p 8) :le) size)))
(defun ap-new (s kind parent slot out)
  "a new object of KIND on system index S written to OUT -> its index, or 8192 when full"
  (declare (type u64 s kind parent slot out))
  (let ((o +ap-objects+))
    (dotimes (i +ap-objects+) (when (and (= o +ap-objects+) (= (aref *apo-h* i) 0)) (setq o i)))
    (when (< o +ap-objects+)
      (setf (aref *apo-h* o) *ap-next* (aref *apo-kind* o) kind (aref *apo-sys* o) s (aref *apo-parent* o) parent
            (aref *apo-slot* o) slot (aref *apo-points* o) 0)
      (setq *ap-next* (+ *ap-next* 1))
      (when (/= out 0) (mem-write 64 out (aref *apo-h* o) :le)))
    o))

;;; ---- systems ------------------------------------------------------------------------------------------
;;; SystemOptions (56 bytes, id #x010107D5): max sources #x10 (1..64), materials #x14 (1..64), #x18 (6),
;;; reflection order #x1C (1 or 2), frame samples #x20 (256..4096, powers of 2), speed #x24 and max path
;;; length #x28 (f32, above 2^-23, at most 1372), flags #x2C (0..31; bit 0 only with 512 samples).
;;; SystemMemory (48 bytes, id #x010107D4): CPU memory #x10 and size #x18, GPU #x20 and size #x28.

(defun ap-f32-ok (x)
  "f32 bits X above 2^-23 and at most 1372 (positive floats order as their bits)"
  (declare (type u64 x))
  (and (= (ldb (byte 1 31) x) 0) (> x #x34000000) (<= x #x44AB8000)))
(defun ap-options (o)
  (declare (type u64 o))
  (let ((fs (mem-read 32 (+ o #x20) :le)) (fl (mem-read 32 (+ o #x2C) :le)))
    (cond ((not (ap-desc-p o #x010107D5 56)) +ap-desc+)
          ((or (= (mem-read 32 (+ o #x10) :le) 0) (> (mem-read 32 (+ o #x10) :le) 64)
               (= (mem-read 32 (+ o #x14) :le) 0) (> (mem-read 32 (+ o #x14) :le) 64)
               (/= (mem-read 32 (+ o #x18) :le) 6) (= (mem-read 32 (+ o #x1C) :le) 0) (> (mem-read 32 (+ o #x1C) :le) 2))
           +ap-arg+)
          ((not (or (= fs 256) (= fs 512) (= fs 1024) (= fs 2048) (= fs 4096))) +ap-arg+)
          ((or (not (ap-f32-ok (mem-read 32 (+ o #x24) :le))) (not (ap-f32-ok (mem-read 32 (+ o #x28) :le)))
               (> fl 31) (and (logbitp 0 fl) (/= fs 512)))
           +ap-arg+)
          ((logbitp 0 fl) +ap-arg+)                     ; GPU memory: not known (*unverified*)
          (t 0))))
;; the CPU memory's bytes ([ANYPS5]'s formula: per source, per path, the frame, the delay line of the
;; longest path at 48 kHz, materials, and the flags' extras)
(defun ap-memory (o)
  (declare (type u64 o))
  (let* ((src (mem-read 32 (+ o #x10) :le)) (ord (mem-read 32 (+ o #x1C) :le)) (fs (mem-read 32 (+ o #x20) :le))
         (fl (mem-read 32 (+ o #x2C) :le)) (paths (* src (if (= ord 1) 6 36)))
         (delay (* (/ (float (bits-f32 (mem-read 32 (+ o #x28) :le)) 1d0) (float (bits-f32 (mem-read 32 (+ o #x24) :le)) 1d0)) 48000d0))
         (cap (let ((i (fcvt-to-int :f64 :rtz (f64-bits delay) 0 #xFFFFFFFF))) (if (< (float i 1d0) delay) (+ i 1) i)))
         (b (+ (* src 1024) (* paths (+ (* 32 (+ ord 2)) 8928)))))
    (setq b (+ b (if (= fs 256) 2048 (* 4 fs)) (* 4 cap src)))
    (setq b (+ b (logand b 15)))
    (setq b (+ b (* 160 paths) 12352 (* 4208 (mem-read 32 (+ o #x14) :le))))
    (when (= fs 256) (setq b (+ b (* src (if (logbitp 1 fl) 36896 16416)))))
    (when (logbitp 2 fl) (setq b (+ b 2000656)))
    (when (logbitp 3 fl) (setq b (+ b (* 288 paths))))
    (when (logbitp 4 fl) (setq b (+ b (* 144 paths))))
    (- (+ b 5368) (logxor (logand b 15) 8))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemQueryMemory" :ret :i32 :args ((o :addr) (m :addr))
  (cond ((or (= o 0) (= m 0)) +ap-null+)
        ((not (ap-desc-p m #x010107D4 48)) +ap-desc+)
        (t (dotimes (k 4) (mem-write 64 (+ m 16 (* 8 k)) 0 :le))
           (let ((r (ap-options o)))
             (when (= r 0) (mem-write 64 (+ m #x18) (ap-memory o) :le))
             r))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemCreate" :ret :i32 :args ((o :addr) (m :addr) (out :addr))
  (cond ((or (= o 0) (= m 0) (= out 0)) +ap-arg+)
        ((not (ap-desc-p m #x010107D4 48)) +ap-arg+)
        ((/= (ap-options o) 0) (ap-options o))
        (t (let ((p (mem-read 64 (+ m #x10) :le)) (s +ap-systems+))
             (dotimes (i +ap-systems+) (when (and (= s +ap-systems+) (= (aref *aps-h* i) 0)) (setq s i)))
             (cond ((or (= p 0) (/= (logand p 7) 0) (< (mem-read 64 (+ m #x18) :le) (ap-memory o))
                        (/= (mem-read 64 (+ m #x28) :le) 0) (/= (ap-sys p) +ap-systems+))
                    +ap-arg+)
                   ((= s +ap-systems+) +ap-full+)
                   (t (mem-write 64 out p :le)
                      (mem-write 64 p #x4D45545359535041 :le)                       ; "APSYSTEM"
                      (setf (aref *aps-h* s) p (aref *aps-size* s) (mem-read 64 (+ m #x18) :le)
                            (aref *aps-frame* s) (mem-read 32 (+ o #x20) :le) (aref *aps-src* s) (mem-read 32 (+ o #x10) :le)
                            (aref *aps-mat* s) (mem-read 32 (+ o #x14) :le)
                            (aref *aps-paths* s) (if (= (mem-read 32 (+ o #x1C) :le) 1) 6 36)
                            (aref *aps-speed* s) (mem-read 32 (+ o #x24) :le) (aref *aps-lock* s) 0)
                      0))))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemDestroy" :ret :i32 :args ((h :u64))
  (let ((s (ap-sys h)))
    (cond ((= s +ap-systems+) +ap-arg+)
          ((/= (aref *aps-lock* s) 0) +ap-arg+)                     ; held by the caller
          (t (dotimes (o +ap-objects+) (when (and (/= (aref *apo-h* o) 0) (= (aref *apo-sys* o) s)) (setf (aref *apo-h* o) 0)))
             (dotimes (k +ap-sources+) (when (and (/= (aref *apr-obj* k) 0) (= (aref *apo-sys* (- (aref *apr-obj* k) 1)) s))
                                         (setf (aref *apr-obj* k) 0)))
             (mem-write 64 h 0 :le)
             (setf (aref *aps-h* s) 0)
             0))))
;; (handles capacity) -> the count; the newest first
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemEnumHandles" :ret :i32 :args ((out :addr) (cap :u32))
  (if (and (= out 0) (/= (wrap 32 cap) 0))
      +ap-arg+
      (let ((n 0))
        (dotimes (i +ap-systems+)
          (let ((s (- +ap-systems+ 1 i)))
            (when (/= (ap-sys (aref *aps-h* s)) +ap-systems+)
              (when (and (/= out 0) (< n (wrap 32 cap))) (mem-write 64 (+ out (* 8 n)) (aref *aps-h* s) :le))
              (setq n (+ n 1)))))
        n)))
;; SystemInfo (48 bytes): memory, its size, index, frame samples, 1, max sources, materials, paths a
;; source, speed
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemQueryInfo" :ret :i32 :args ((h :u64) (info :addr) (size :usize))
  (let ((s (ap-sys h)))
    (if (or (= s +ap-systems+) (= info 0) (/= size 48))
        +ap-handle+
        (progn (mem-write 64 info h :le) (mem-write 64 (+ info 8) (aref *aps-size* s) :le) (mem-write 32 (+ info 16) s :le)
               (mem-write 32 (+ info 20) (aref *aps-frame* s) :le) (mem-write 32 (+ info 24) 1 :le)
               (mem-write 32 (+ info 28) (aref *aps-src* s) :le) (mem-write 32 (+ info 32) (aref *aps-mat* s) :le)
               (mem-write 32 (+ info 36) (aref *aps-paths* s) :le) (mem-write 32 (+ info 40) (aref *aps-speed* s) :le)
               0))))
;; locks: one guest thread runs at a time here, so a lock is a depth
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemLock" :ret :i32 :args ((h :u64))
  (let ((s (ap-sys h))) (if (= s +ap-systems+) +ap-handle+ (progn (setf (aref *aps-lock* s) (+ (aref *aps-lock* s) 1)) 0))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemUnlock" :ret :i32 :args ((h :u64))
  (let ((s (ap-sys h)))
    (cond ((= s +ap-systems+) +ap-handle+)
          ((= (aref *aps-lock* s) 0) +ap-arg+)
          (t (setf (aref *aps-lock* s) (- (aref *aps-lock* s) 1)) 0))))

;;; ---- attributes: Attribute (32 bytes): id, value #x8, size #x10. A list's checks: a list when a
;;; count, each value not 0 and its size not 0. Taken, not applied (no propagation)

(defun ap-attrs-ok (a n)
  (declare (type u64 a n))
  (if (and (/= n 0) (= a 0))
      nil
      (let ((ok t))
        (dotimes (i n)
          (when (or (= (mem-read 64 (+ a (* 32 i) 8) :le) 0) (= (mem-read 64 (+ a (* 32 i) 16) :le) 0)) (setq ok nil)))
        ok)))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemSetAttributes" :ret :i32 :args ((h :u64) (a :addr) (n :u32))
  (cond ((= (ap-sys h) +ap-systems+) +ap-arg+)
        ((not (ap-attrs-ok a (wrap 32 n))) +ap-arg+)
        (t 0)))
(defhle "libSceAudioPropagation" "sceAudioPropagationPortalSetAttributes" :ret :i32 :args ((h :u64) (a :addr) (n :u32))
  (cond ((= (ap-obj h +ap-portal+) +ap-objects+) +ap-arg+)
        ((not (ap-attrs-ok a (wrap 32 n))) +ap-arg+)
        (t 0)))

;; (attributes count): each one's value written with its defaults: 0 position (12 bytes), 1 direction
;; (0 0 1), 2 {3, 100, 1, 1}, 3 {1, 30, 0.7, 270}, 4 16 bytes, 5 4, 6 and 7 8, #x10001 16, #x10002
;; {0.5 0.5 0.5}, #x10003 (0 0 1), #x10004 (0 1 0); after the checks: a value; sizes 0..7 16 16 16 16
;; 24 8 16 8, #x10000 16, #x10001 16 (two rooms) and #x20000 8 (a room or 0), the rooms live; #x10002..05
;; 16
(defun ap-reset-check (a)
  (declare (type u64 a))
  (let ((id (mem-read 32 a :le)) (v (mem-read 64 (+ a 8) :le)) (size (mem-read 64 (+ a 16) :le)))
    (cond ((= v 0) +ap-null+)
          ((> id #x10000)
           (cond ((not (or (= id #x10001) (= id #x20000) (and (>= id #x10002) (<= id #x10005)))) +ap-arg+)
                 ((/= size (if (= id #x20000) 8 16)) +ap-arg+)
                 ((= id #x10001) (if (or (= (ap-obj (mem-read 64 v :le) +ap-room+) +ap-objects+)
                                         (= (ap-obj (mem-read 64 (+ v 8) :le) +ap-room+) +ap-objects+)) +ap-handle+ 0))
                 ((= id #x20000) (if (and (/= (mem-read 64 v :le) 0) (= (ap-obj (mem-read 64 v :le) +ap-room+) +ap-objects+)) +ap-handle+ 0))
                 (t 0)))
          ((<= id 7) (if (/= size (case id (4 24) (5 8) (7 8) (otherwise 16))) +ap-arg+ 0))
          ((= id 10) +ap-arg+)                                         ; not known (*unverified*)
          ((or (/= id #x10000) (/= size 16)) +ap-arg+)
          (t 0))))
(defhle "libSceAudioPropagation" "sceAudioPropagationResetAttributes" :ret :i32 :args ((a :addr) (n :u32))
  (cond ((= a 0) +ap-null+)
        ((= (wrap 32 n) 0) +ap-arg+)
        (t (let ((r 0))
             (dotimes (i (wrap 32 n)) (when (= r 0) (setq r (ap-reset-check (+ a (* 32 i))))))
             (dotimes (i (wrap 32 n))
               (when (= r 0)
                 (let* ((e (+ a (* 32 i))) (id (mem-read 32 e :le)) (v (mem-read 64 (+ e 8) :le)))
                   (if (or (= id #x10000) (> id #x10004))
                       (setq r +ap-arg+)
                       (let ((w0 0) (w1 0) (w2 0) (w3 0)
                             (bytes (case id ((0 1 #x10002 #x10003 #x10004) 12) ((2 3 4 #x10001) 16) (5 4) (otherwise 8))))
                         (case id
                           (1 (setq w2 #x3F800000))
                           (2 (setq w0 3 w1 #x42C80000 w2 #x3F800000 w3 #x3F800000))
                           (3 (setq w0 #x3F800000 w1 #x41F00000 w2 #x3F333333 w3 #x43870000))
                           (#x10002 (setq w0 #x3F000000 w1 #x3F000000 w2 #x3F000000))
                           (#x10003 (setq w2 #x3F800000))
                           (#x10004 (setq w1 #x3F800000))
                           (otherwise nil))
                         (dotimes (k (floor bytes 4))
                           (mem-write 32 (+ v (* 4 k)) (case k (0 w0) (1 w1) (2 w2) (otherwise w3)) :le)))))))
             r))))

;;; ---- rooms, portals, materials ----------------------------------------------------------------------
(defun ap-create (h kind out)
  (declare (type u64 h kind out))
  (let ((s (ap-sys h)))
    (cond ((or (= out 0) (= s +ap-systems+)) +ap-arg+)
          ((= (ap-new s kind 0 0 out) +ap-objects+) +ap-full+)          ; *unverified*: out of room
          (t 0))))
(defun ap-destroy (h o kind)
  (declare (type u64 h o kind))
  (let ((i (ap-obj o kind)))
    (if (or (= i +ap-objects+) (/= (aref *aps-h* (aref *apo-sys* i)) h))
        +ap-arg+
        (progn (when (= kind +ap-source+)
                 (dotimes (k +ap-objects+)
                   (when (and (/= (aref *apo-h* k) 0) (= (aref *apo-kind* k) +ap-path+) (= (aref *apo-parent* k) i))
                     (setf (aref *apo-h* k) 0)))
                 (dotimes (k +ap-sources+) (when (= (aref *apr-obj* k) (+ i 1)) (setf (aref *apr-obj* k) 0))))
               (setf (aref *apo-h* i) 0)
               0))))
(defhle "libSceAudioPropagation" "sceAudioPropagationRoomCreate" :ret :i32 :args ((h :u64) (out :addr)) (ap-create h +ap-room+ out))
(defhle "libSceAudioPropagation" "sceAudioPropagationRoomDestroy" :ret :i32 :args ((h :u64) (o :u64)) (ap-destroy h o +ap-room+))
;; PortalParams (96 bytes, id #x010107D8): a 4x4 matrix #x10, two rooms #x50 (of the system)
(defhle "libSceAudioPropagation" "sceAudioPropagationPortalCreate" :ret :i32 :args ((h :u64) (p :addr) (out :addr))
  (let ((r0 (if (= p 0) 0 (ap-obj (mem-read 64 (+ p #x50) :le) +ap-room+)))
        (r1 (if (= p 0) 0 (ap-obj (mem-read 64 (+ p #x58) :le) +ap-room+))))
    (cond ((or (= p 0) (not (ap-desc-p p #x010107D8 96))) +ap-arg+)
          ((or (= r0 +ap-objects+) (= r1 +ap-objects+)
               (/= (aref *aps-h* (aref *apo-sys* r0)) h) (/= (aref *aps-h* (aref *apo-sys* r1)) h))
           +ap-arg+)
          (t (ap-create h +ap-portal+ out)))))
(defhle "libSceAudioPropagation" "sceAudioPropagationPortalDestroy" :ret :i32 :args ((h :u64) (o :u64)) (ap-destroy h o +ap-portal+))
;; a material (64 bytes, id #x010107D1; its six absorptions from #x20, not used here)
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemRegisterMaterial" :ret :i32 :args ((h :u64) (m :addr) (out :addr))
  (if (not (ap-desc-p m #x010107D1 64)) +ap-arg+ (ap-create h +ap-material+ out)))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemUnregisterMaterial" :ret :i32 :args ((o :u64))
  (let ((i (ap-obj o +ap-material+))) (if (= i +ap-objects+) +ap-arg+ (progn (setf (aref *apo-h* i) 0) 0))))

;;; ---- sources and paths -------------------------------------------------------------------------------
;;; SourceInfo (80 bytes): system, position #x8, direction #x18 (0 0 1), attribute 2 #x28 ({3, 100, 1,
;;; 1}), attribute 3 #x38 ({1, 30, 0.7, 270}), path capacity #x48 (36). Attributes 0..3 (16 bytes)
;;; set the position, direction, attribute 2 and 3. 36 paths a source (handles made with it), each an
;;; AudioPath (224 bytes, id #x010107D3: 4 points of 48 bytes, id #x010107D2, from #x10; a count #xD0;
;;; flags #xD4: 1 invalid, 2 through a portal).

(defun ap-src (o)
  "a source object's slot, 512 when none"
  (declare (type u64 o))
  (let ((k +ap-sources+)) (dotimes (i +ap-sources+) (when (= (aref *apr-obj* i) (+ o 1)) (setq k i))) k))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceCreate" :ret :i32 :args ((h :u64) (out :addr))
  (let ((s (ap-sys h)) (k +ap-sources+))
    (dotimes (i +ap-sources+) (when (and (= k +ap-sources+) (= (aref *apr-obj* i) 0)) (setq k i)))
    (cond ((or (= out 0) (= s +ap-systems+)) +ap-arg+)
          ((= k +ap-sources+) +ap-full+)                              ; *unverified*: out of room
          (t (let ((o (ap-new s +ap-source+ 0 0 out)) (made 0))
               (if (= o +ap-objects+)
                   +ap-full+
                   (progn (dotimes (p 36) (when (< (ap-new s +ap-path+ o p 0) +ap-objects+) (setq made (+ made 1))))
                          (if (< made 36)
                              (progn (ap-destroy h (aref *apo-h* o) +ap-source+) +ap-full+)
                              (let ((b (* 20 k)))
                                (setf (aref *apr-obj* k) (+ o 1))
                                (dotimes (w 20) (setf (aref *apr-info* (+ b w)) 0))
                                (setf (aref *apr-info* b) (wrap 32 h) (aref *apr-info* (+ b 1)) (ash h -32)
                                      (aref *apr-info* (+ b 8)) #x3F800000 (aref *apr-info* (+ b 10)) 3
                                      (aref *apr-info* (+ b 11)) #x42C80000 (aref *apr-info* (+ b 12)) #x3F800000
                                      (aref *apr-info* (+ b 13)) #x3F800000 (aref *apr-info* (+ b 14)) #x3F800000
                                      (aref *apr-info* (+ b 15)) #x41F00000 (aref *apr-info* (+ b 16)) #x3F333333
                                      (aref *apr-info* (+ b 17)) #x43870000 (aref *apr-info* (+ b 18)) 36)
                                0)))))))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceDestroy" :ret :i32 :args ((h :u64) (o :u64)) (ap-destroy h o +ap-source+))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceSetAttributes" :ret :i32 :args ((o :u64) (a :addr) (n :u32))
  (let ((i (ap-obj o +ap-source+)))
    (cond ((= i +ap-objects+) +ap-arg+)
          ((not (ap-attrs-ok a (wrap 32 n))) +ap-arg+)
          (t (let ((r 0))
               (dotimes (j (wrap 32 n))
                 (let ((id (mem-read 32 (+ a (* 32 j)) :le)) (size (mem-read 64 (+ a (* 32 j) 16) :le)))
                   (when (and (<= id 3) (/= size 16)) (setq r +ap-arg+))))
               (when (= r 0)
                 (let ((b (* 20 (ap-src i))))
                   (dotimes (j (wrap 32 n))
                     (let* ((e (+ a (* 32 j))) (id (mem-read 32 e :le)) (v (mem-read 64 (+ e 8) :le)))
                       (when (<= id 3)
                         (dotimes (w (if (< id 2) 3 4))
                           (setf (aref *apr-info* (+ b (case id (0 2) (1 6) (2 10) (otherwise 14)) w)) (mem-read 32 (+ v (* 4 w)) :le))))))))
               r)))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceQueryInfo" :ret :i32 :args ((o :u64) (info :addr))
  (let ((i (ap-obj o +ap-source+)))
    (cond ((= i +ap-objects+) +ap-handle+)
          ((= info 0) +ap-null+)
          (t (let ((b (* 20 (ap-src i)))) (dotimes (w 20) (mem-write 32 (+ info (* 4 w)) (aref *apr-info* (+ b w)) :le))) 0))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceGetAudioPathCount" :ret :i32 :args ((o :u64) (out :addr))
  (cond ((= (ap-obj o +ap-source+) +ap-objects+) +ap-handle+)
        ((= out 0) +ap-arg+)
        (t (mem-write 32 out 36 :le) 0)))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceGetAudioPath" :ret :i32 :args ((o :u64) (idx :u32) (out :addr))
  (let ((i (ap-obj o +ap-source+)) (p +ap-objects+))
    (cond ((= i +ap-objects+) +ap-handle+)
          ((= out 0) +ap-null+)
          ((>= (wrap 32 idx) 36) +ap-arg+)
          (t (dotimes (k +ap-objects+)
               (when (and (/= (aref *apo-h* k) 0) (= (aref *apo-kind* k) +ap-path+) (= (aref *apo-parent* k) i)
                          (= (aref *apo-slot* k) (wrap 32 idx)))
                 (setq p k)))
             (mem-write 64 out (if (= p +ap-objects+) 0 (aref *apo-h* p)) :le)
             0))))
(defhle "libSceAudioPropagation" "sceAudioPropagationPathGetNumPoints" :ret :i32 :args ((p :u64) (out :addr))
  (let ((i (ap-obj p 0)))
    (cond ((= i +ap-objects+) +ap-handle+)
          ((or (/= (aref *apo-kind* i) +ap-path+) (= out 0)) +ap-arg+)
          (t (mem-write 32 out (aref *apo-points* i) :le) 0))))
;; a path's data: the descriptor, at most 4 points (each its descriptor), flags 1 and 2 only, a gain
;; finite and not below 0 -> its point count, or #xFFFFFFFF when refused
(defun ap-path-data (d gain)
  (declare (type u64 d gain))
  (let ((n (if (= d 0) 0 (mem-read 32 (+ d #xD0) :le))))
    (if (or (= d 0) (not (ap-desc-p d #x010107D3 224)) (> n 4) (/= (logand (mem-read 32 (+ d #xD4) :le) #xFFFFFFFC) 0)
            (/= (ldb (byte 1 31) gain) 0) (= (logand gain #x7F800000) #x7F800000))
        #xFFFFFFFF
        (let ((ok 1))
          (dotimes (k n) (unless (ap-desc-p (+ d #x10 (* 48 k)) #x010107D2 48) (setq ok 0)))
          (if (= ok 1) n #xFFFFFFFF)))))
;; (path data gain in XMM0)
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceSetAudioPath" :ret :i32 :args ((p :u64) (d :addr) (gain :f32))
  (let ((i (ap-obj p +ap-path+)) (n (ap-path-data d (logand (hle-xmm 0) #xFFFFFFFF))))
    (cond ((or (= i +ap-objects+) (= n #xFFFFFFFF)) +ap-arg+)
          (t (setf (aref *apo-points* i) n) 0))))
;; (source entries count): PathEntry (40 bytes, id #x010107D9): path #x10 (the source's), data #x18,
;; gain #x20
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceSetAudioPaths" :ret :i32 :args ((o :u64) (e :addr) (n :u32))
  (let ((i (ap-obj o +ap-source+)) (r 0))
    (if (or (= i +ap-objects+) (and (/= (wrap 32 n) 0) (= e 0)))
        +ap-arg+
        (progn (dotimes (k (wrap 32 n))
                 (let* ((x (+ e (* 40 k))) (p (ap-obj (mem-read 64 (+ x 16) :le) +ap-path+)))
                   (when (or (not (ap-desc-p x #x010107D9 40)) (= p +ap-objects+) (/= (aref *apo-parent* p) i)
                             (= (ap-path-data (mem-read 64 (+ x 24) :le) (mem-read 32 (+ x 32) :le)) #xFFFFFFFF))
                     (setq r +ap-arg+))))
               (when (= r 0)
                 (dotimes (k (wrap 32 n))
                   (let ((x (+ e (* 40 k))))
                     (setf (aref *apo-points* (ap-obj (mem-read 64 (+ x 16) :le) +ap-path+))
                           (ap-path-data (mem-read 64 (+ x 24) :le) (mem-read 32 (+ x 32) :le))))))
               r))))
;; (source rays ray-count order paths path-count): no rays here, so no path is found: each output
;; path (its descriptor checked) gets 0 points and the invalid flag
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceCalculateAudioPaths" :ret :i32 :args ((o :u64) (rays :addr) (nr :u32) (order :u32) (paths :addr) (np :u32))
  (cond ((= (ap-obj o +ap-source+) +ap-objects+) +ap-handle+)
        ((or (= rays 0) (= paths 0)) +ap-null+)
        (t (let ((r 0))
             (dotimes (k (wrap 32 np)) (unless (ap-desc-p (+ paths (* 224 k)) #x010107D3 224) (setq r +ap-arg+)))
             (when (= r 0)
               (dotimes (k (wrap 32 np))
                 (mem-write 32 (+ paths (* 224 k) #xD0) 0 :le) (mem-write 32 (+ paths (* 224 k) #xD4) 1 :le)))
             r))))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceQueryAudioPaths" :ret :i32 :args ((o :u64) (paths :addr) (size :usize))
  (cond ((= (ap-obj o +ap-source+) +ap-objects+) +ap-handle+)
        ((= paths 0) +ap-null+)
        (t 0)))
;; rays: none (a count of 0)
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemGetRays" :ret :i32 :args ((h :u64) (rays :addr) (out :addr))
  (cond ((or (= (ap-sys h) +ap-systems+) (= rays 0) (= out 0)) +ap-arg+)
        (t (mem-write 32 out 0 :le) 0)))
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceGetRays" :ret :i32 :args ((o :u64) (rays :addr) (out :addr))
  (cond ((or (= (ap-obj o +ap-source+) +ap-objects+) (= rays 0) (= out 0)) +ap-arg+)
        (t (mem-write 32 out 0 :le) 0)))
(defhle "libSceAudioPropagation" "sceAudioPropagationSystemSetRays" :ret :i32 :args ((h :u64) (rays :addr) (n :u32))
  (cond ((= (ap-sys h) +ap-systems+) +ap-arg+)
        ((and (/= (wrap 32 n) 0) (= rays 0)) +ap-arg+)
        (t 0)))                                                          ; rays taken, not traced

;; (system infos count): RenderInfo (48 bytes, id #x010107D6): source #x10 (of the system), output
;; #x18, its bytes #x20, format #x28, channels #x2C; at most the system's sources. Silence: the
;; output's bytes, at most a frame of f32 samples of its channels (*unverified*)
(defhle "libSceAudioPropagation" "sceAudioPropagationSourceRender" :ret :i32 :args ((h :u64) (infos :addr) (n :u32))
  (let ((s (ap-sys h)) (n (wrap 32 n)) (r 0))
    (if (or (= infos 0) (= n 0) (= s +ap-systems+) (> n (aref *aps-src* s)))
        +ap-arg+
        (progn (dotimes (k n)
                 (let* ((x (+ infos (* 48 k))) (o (ap-obj (mem-read 64 (+ x 16) :le) +ap-source+)))
                   (when (or (not (ap-desc-p x #x010107D6 48)) (= o +ap-objects+) (/= (aref *apo-sys* o) s)) (setq r +ap-arg+))))
               (when (= r 0)
                 (dotimes (k n)
                   (let* ((x (+ infos (* 48 k))) (out (mem-read 64 (+ x #x18) :le))
                          (bytes (min (mem-read 64 (+ x #x20) :le) (* 4 (aref *aps-frame* s) (max 1 (mem-read 32 (+ x #x2C) :le))))))
                     (when (/= out 0) (dotimes (b (floor bytes 4)) (mem-write 32 (+ out (* 4 b)) 0 :le))))))
               r))))

;;; ---- report handlers: 2 categories of 8 slots; a registration the slot's number + 1; none called ----
(defap-table 16 u64 *ap-reports*)
(defhle "libSceAudioPropagation" "sceAudioPropagationReportRegisterHandler" :ret :i32 :args ((cat :u32) (fn :addr) (user :addr) (out :addr))
  (cond ((>= (wrap 32 cat) 2) #xFFFFFFFC)
        ((= fn 0) #xFFFFFFFE)
        (t (let ((s 8))
             (dotimes (i 8) (when (and (= s 8) (= (aref *ap-reports* (+ (* 8 (wrap 32 cat)) i)) 0)) (setq s i)))
             (if (= s 8)
                 #xFFFFFFFD
                 (let ((k (+ (* 8 (wrap 32 cat)) s)))
                   (setf (aref *ap-reports* k) fn)
                   (when (/= out 0) (mem-write 64 out (+ k 1) :le))
                   0))))))
(defhle "libSceAudioPropagation" "sceAudioPropagationReportUnregisterHandler" :ret :i32 :args ((h :addr))
  (if (or (< h 1) (> h 16) (= (aref *ap-reports* (- h 1)) 0))
      #xFFFFFFFF
      (progn (setf (aref *ap-reports* (- h 1)) 0) 0)))
;; (category handle result operation function format ...): a report to the handlers (none called here)
(defhle "libSceAudioPropagation" "sceAudioPropagationReportApi" :ret :i32 :args ((cat :u32) (handle :u64) (result :i32) (operation :i32) (function :addr) (format :addr)) :variadic 1 (if (>= (wrap 32 cat) 2) +ap-arg+ 0))

;;; AudioPath / Material / Portal info queries and unnamed NIDs: no propagation
;;; state beyond the handle table is kept, so each returns 0 cleanly.
(defhle "libSceAudioPropagation" "sceAudioPropagationAudioPathQueryInfo" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "sceAudioPropagationMaterialQueryInfo" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "sceAudioPropagationPortalQueryInfo" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "#TrQMW7ARZXY" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "#fOTrQvqzABM" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "#mdH4mANi9GI" :ret :i32 :args () 0)
(defhle "libSceAudioPropagation" "#o0gGIp1vd6A" :ret :i32 :args () 0)
