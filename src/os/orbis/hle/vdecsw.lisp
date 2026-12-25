;;;; vdecsw.lisp - libSceVdecsw: the software AVC decoder, made and fed but giving no picture.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As Videodec2 (vdec2.lisp) there is no video decoding: compute queues and decoders are made and
;;;; checked, each access unit is taken (its input result queued for TrySyncDecodeInput, no frame
;;;; from it), an output buffer is kept, and TrySyncDecodeOutput answers DECODE_PENDING: no picture
;;;; ever comes. Facts from [KYTYPS5] src/libs/libVdecsw.cpp (the error codes #x8151xxxx, the
;;;; structures, the checks of each call and their order, the frame buffer's size) and [ANYPS5]
;;;; core/libs/prx/libSceVdecsw/Export.cpp (SyncDecodeInput and SyncDecodeOutput, TrySync's in a
;;;; loop; the picture infos of an output with no picture answer 0). No code taken.
;;;;
;;;;   ComputeMemoryInfo {u64 size 24, cpu-gpu size #x8, *cpu-gpu #x10}
;;;;   ComputeConfigInfo {u64 size 16, u16 pipe #x8 (0..4), queue #xA (0..7), u8 check #xC, reserved
;;;;                      #xD, u16 reserved #xE}
;;;;   ConfigInfo (80)   {u64 size, u32 resource #x8 (1), codec #xC (1 AVC), profile #x10, level #x14,
;;;;                      s32 width #x18, height #x1C, dpb frames #x20, u32 queue depth #x24 (1..8),
;;;;                      *compute queue #x28, affinity #x30, s32 priority #x38, u8 progressive #x3C,
;;;;                      check #x3D, reserved #x3E, s8 extra dpb #x3F, *extra #x40, u8 no sync
;;;;                      input #x48, u32 max pending sync #x4C}
;;;;   MemoryInfo (72)   {u64 size, cpu size #x8, *cpu #x10, gpu size #x18, *gpu #x20, cpu-gpu size
;;;;                      #x28, *cpu-gpu #x30, max frame buffer #x38, u32 alignment #x40, reserved}
;;;;   InputData (48)    {u64 size, *au #x8, au size #x10, pts, dts, attached data}
;;;;   InputResult (24)  {u64 size, *decoded au #x8, u32 frames #x10, reserved}
;;;;   FrameBuffer (24)  {u64 size, *data #x8, size #x10}
;;;;   OutputInfo (56)   {u64 size, u8 valid, last, error, pictures #xB, ...}
;;;;
;;;; A compute queue is 8 bytes of the game's memory {u16 pipe, u16 queue, u32 decoders}. A decoder
;;;; is its CPU memory (+vdsw-state+ bytes, this file's layout): a magic, the queue, the config's
;;;; depth, pending, no-sync and frame size, the output buffer and a ring of +vdsw-ring+ inputs.

(in-package :os.orbis)

(defconstant +vdsw-api-fail+ #x81510100)
(defconstant +vdsw-struct-size+ #x81510101)
(defconstant +vdsw-argument-pointer+ #x81510102)
(defconstant +vdsw-decoder-instance+ #x81510103)
(defconstant +vdsw-memory-size+ #x81510104)
(defconstant +vdsw-memory-pointer+ #x81510105)
(defconstant +vdsw-frame-buffer-size+ #x81510106)
(defconstant +vdsw-frame-buffer-pointer+ #x81510107)
(defconstant +vdsw-frame-buffer-alignment+ #x81510108)
(defconstant +vdsw-access-unit-size+ #x8151010D)
(defconstant +vdsw-access-unit-pointer+ #x8151010E)
(defconstant +vdsw-output-info+ #x8151010F)
(defconstant +vdsw-compute-queue+ #x81510110)
(defconstant +vdsw-input-queue-full+ #x81510113)
(defconstant +vdsw-output-buffer-full+ #x81510114)
(defconstant +vdsw-input-queue-empty+ #x81510116)
(defconstant +vdsw-decode-pending+ #x81510117)
(defconstant +vdsw-output-buffer-empty+ #x81510118)
(defconstant +vdsw-config-info+ #x81510200)
(defconstant +vdsw-compute-pipe-id+ #x81510201)
(defconstant +vdsw-compute-queue-id+ #x81510202)
(defconstant +vdsw-resource-type+ #x81510203)
(defconstant +vdsw-codec-type+ #x81510204)
(defconstant +vdsw-input-queue-depth+ #x81510206)
(defconstant +vdsw-dpb-frame-count+ #x81510209)
(defconstant +vdsw-frame-width-height+ #x8151020A)
(defconstant +vdsw-extra-config-info+ #x8151020B)

(defconstant +vdsw-queues+ 40)
(defconstant +vdsw-decoders+ 32)
(defconstant +vdsw-ring+ 16)
(defconstant +vdsw-state+ 256)
(defconstant +vdsw-magic+ #x57534456)                  ; "VDSW"
(declaim (type (simple-array u64 (40)) *vdsw-queue*) (type (simple-array u64 (32)) *vdsw-dec*))
(defparameter *vdsw-queue* (make-array 40 :element-type 'u64 :initial-element 0))
(defparameter *vdsw-dec* (make-array 32 :element-type 'u64 :initial-element 0))

;; a decoder's words: magic 0, queue 8, depth #x10, max pending #x14, no sync #x18, frame size #x20,
;; output buffer #x28 and its size #x30 (0 none), ring head #x38, count #x3C, the ring's AUs from #x40
(defun vdsw-dec-p (d)
  (declare (type u64 d))
  (let ((f nil)) (dotimes (i +vdsw-decoders+) (when (and (/= d 0) (= (aref *vdsw-dec* i) d)) (setq f t))) f))
(defun vdsw-queue-slot (q)
  "a live compute queue's slot, 40 when Q is none"
  (declare (type u64 q))
  (let ((s +vdsw-queues+))
    (dotimes (i +vdsw-queues+) (when (and (/= q 0) (= (aref *vdsw-queue* i) q)) (setq s i)))
    s))

(defun vdsw-check-config (c)
  (declare (type u64 c))
  (cond ((= c 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 c :le) 80) +vdsw-struct-size+)
        ((/= (mem-read 32 (+ c 8) :le) 1) +vdsw-resource-type+)
        ((/= (mem-read 32 (+ c #xC) :le) 1) +vdsw-codec-type+)
        ((/= (mem-read 8 (+ c #x3E)) 0) +vdsw-config-info+)
        ((/= (mem-read 64 (+ c #x40) :le) 0) +vdsw-extra-config-info+)
        ((or (= (mem-read 32 (+ c #x24) :le) 0) (> (mem-read 32 (+ c #x24) :le) 8)) +vdsw-input-queue-depth+)
        ((or (< (sext 32 (mem-read 32 (+ c #x20) :le)) 1) (logbitp 7 (mem-read 8 (+ c #x3F)))) +vdsw-dpb-frame-count+)
        ((or (< (sext 32 (mem-read 32 (+ c #x18) :le)) 1) (< (sext 32 (mem-read 32 (+ c #x1C) :le)) 1))
         +vdsw-frame-width-height+)
        (t 0)))
;; AVC: a 256-byte pitch by the height to 16 lines, x 3/2, and 4096 bytes of metadata
(defun vdsw-frame-size (c)
  (declare (type u64 c))
  (+ (floor (* (logand (+ (mem-read 32 (+ c #x18) :le) 255) (lognot 255))
               (logand (+ (mem-read 32 (+ c #x1C) :le) 15) (lognot 15)) 3)
            2)
     4096))

(defhle "libSceVdecsw" "sceVdecswQueryComputeMemoryInfo" :ret :i32 :args ((mem :addr))
  (cond ((= mem 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 mem :le) 24) +vdsw-struct-size+)
        (t (mem-write 64 (+ mem 8) 8 :le) 0)))

(defhle "libSceVdecsw" "sceVdecswAllocateComputeQueue" :ret :i32 :args ((cfg :addr) (mem :addr) (out :addr))
  (cond ((or (= cfg 0) (= mem 0) (= out 0)) +vdsw-argument-pointer+)
        ((or (/= (mem-read 64 cfg :le) 16) (/= (mem-read 64 mem :le) 24)) +vdsw-struct-size+)
        ((or (/= (mem-read 8 (+ cfg #xD)) 0) (/= (mem-read 16 (+ cfg #xE) :le) 0)) +vdsw-config-info+)
        ((> (mem-read 16 (+ cfg 8) :le) 4) +vdsw-compute-pipe-id+)
        ((> (mem-read 16 (+ cfg #xA) :le) 7) +vdsw-compute-queue-id+)
        ((< (mem-read 64 (+ mem 8) :le) 8) +vdsw-memory-size+)
        ((or (= (mem-read 64 (+ mem 16) :le) 0) (/= (logand (mem-read 64 (+ mem 16) :le) 3) 0)) +vdsw-memory-pointer+)
        (t (let ((q (mem-read 64 (+ mem 16) :le)) (pipe (mem-read 16 (+ cfg 8) :le)) (id (mem-read 16 (+ cfg #xA) :le))
                 (bad nil) (s +vdsw-queues+))
             (dotimes (i +vdsw-queues+)
               (let ((o (aref *vdsw-queue* i)))
                 (cond ((= o 0) (when (= s +vdsw-queues+) (setq s i)))
                       ((or (= o q) (and (= (mem-read 16 o :le) pipe) (= (mem-read 16 (+ o 2) :le) id))) (setq bad t)))))
             (if (or bad (= s +vdsw-queues+))
                 +vdsw-compute-queue+
                 (progn (mem-write 16 q pipe :le) (mem-write 16 (+ q 2) id :le) (mem-write 32 (+ q 4) 0 :le)
                        (setf (aref *vdsw-queue* s) q)
                        (mem-write 64 out q :le)
                        0))))))

(defhle "libSceVdecsw" "sceVdecswReleaseComputeQueue" :ret :i32 :args ((q :addr))
  (let ((s (vdsw-queue-slot q)))
    (if (or (= s +vdsw-queues+) (/= (mem-read 32 (+ q 4) :le) 0))
        +vdsw-compute-queue+
        (progn (setf (aref *vdsw-queue* s) 0) 0))))

(defhle "libSceVdecsw" "sceVdecswQueryDecoderMemoryInfo" :ret :i32 :args ((cfg :addr) (mem :addr))
  (let ((r (vdsw-check-config cfg)))
    (cond ((/= r 0) r)
          ((= mem 0) +vdsw-argument-pointer+)
          ((/= (mem-read 64 mem :le) 72) +vdsw-struct-size+)
          (t (mem-write 64 (+ mem 8) +vdsw-state+ :le)
             (mem-write 64 (+ mem #x18) 0 :le)
             (mem-write 64 (+ mem #x28) 0 :le)
             (mem-write 64 (+ mem #x38) (vdsw-frame-size cfg) :le)
             (mem-write 32 (+ mem #x40) 256 :le)
             (mem-write 32 (+ mem #x44) 0 :le)
             0))))

(defhle "libSceVdecsw" "sceVdecswCreateDecoder" :ret :i32 :args ((cfg :addr) (mem :addr) (out :addr))
  (let ((r (vdsw-check-config cfg)))
    (cond ((/= r 0) r)
          ((or (= mem 0) (= out 0)) +vdsw-argument-pointer+)
          ((/= (mem-read 64 mem :le) 72) +vdsw-struct-size+)
          ((< (mem-read 64 (+ mem 8) :le) +vdsw-state+) +vdsw-memory-size+)
          ((or (= (mem-read 64 (+ mem #x10) :le) 0) (/= (logand (mem-read 64 (+ mem #x10) :le) 7) 0)) +vdsw-memory-pointer+)
          ((= (vdsw-queue-slot (mem-read 64 (+ cfg #x28) :le)) +vdsw-queues+) +vdsw-compute-queue+)
          ((vdsw-dec-p (mem-read 64 (+ mem #x10) :le)) +vdsw-memory-pointer+)
          (t (let ((d (mem-read 64 (+ mem #x10) :le)) (q (mem-read 64 (+ cfg #x28) :le)) (s +vdsw-decoders+))
               (dotimes (i +vdsw-decoders+) (when (and (= s +vdsw-decoders+) (= (aref *vdsw-dec* i) 0)) (setq s i)))
               (if (= s +vdsw-decoders+)
                   +vdsw-api-fail+
                   (progn
                     (dotimes (i (floor +vdsw-state+ 8)) (mem-write 64 (+ d (* 8 i)) 0 :le))
                     (mem-write 32 d +vdsw-magic+ :le)
                     (mem-write 64 (+ d 8) q :le)
                     (mem-write 32 (+ d #x10) (mem-read 32 (+ cfg #x24) :le) :le)
                     (mem-write 32 (+ d #x14) (mem-read 32 (+ cfg #x4C) :le) :le)
                     (mem-write 32 (+ d #x18) (mem-read 8 (+ cfg #x48)) :le)
                     (mem-write 64 (+ d #x20) (vdsw-frame-size cfg) :le)
                     (mem-write 32 (+ q 4) (+ (mem-read 32 (+ q 4) :le) 1) :le)
                     (setf (aref *vdsw-dec* s) d)
                     (mem-write 64 out d :le)
                     0)))))))

(defhle "libSceVdecsw" "sceVdecswDeleteDecoder" :ret :i32 :args ((d :addr))
  (if (not (vdsw-dec-p d))
      +vdsw-decoder-instance+
      (let ((q (mem-read 64 (+ d 8) :le)))
        (dotimes (i +vdsw-decoders+) (when (= (aref *vdsw-dec* i) d) (setf (aref *vdsw-dec* i) 0)))
        (mem-write 32 (+ q 4) (- (mem-read 32 (+ q 4) :le) 1) :le)
        (mem-write 32 d 0 :le)
        0)))

;; an access unit taken; its input result (no frame) queued unless the decoder syncs no input
(defhle "libSceVdecsw" "sceVdecswSetDecodeInput" :ret :i32 :args ((d :addr) (in :addr))
  (cond ((not (vdsw-dec-p d)) +vdsw-decoder-instance+)
        ((= in 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 in :le) 48) +vdsw-struct-size+)
        ((= (mem-read 64 (+ in 8) :le) 0) +vdsw-access-unit-pointer+)
        ((= (mem-read 64 (+ in #x10) :le) 0) +vdsw-access-unit-size+)
        ((/= (mem-read 32 (+ d #x18) :le) 0) 0)
        (t (let ((n (mem-read 32 (+ d #x3C) :le)) (h (mem-read 32 (+ d #x38) :le)))
             (cond ((>= n (+ (mem-read 32 (+ d #x10) :le) (mem-read 32 (+ d #x14) :le))) +vdsw-input-queue-full+)
                   ((>= n +vdsw-ring+)
                    (say 1 "vdecsw: more than " (udec +vdsw-ring+) " input results waiting: INPUT_QUEUE_FULL")
                    +vdsw-input-queue-full+)
                   (t (mem-write 64 (+ d #x40 (* 8 (mod (+ h n) +vdsw-ring+))) (mem-read 64 (+ in 8) :le) :le)
                      (mem-write 32 (+ d #x3C) (+ n 1) :le)
                      0))))))

(defun vdsw-try-input (d out)
  (declare (type u64 d out))
  (cond ((not (vdsw-dec-p d)) +vdsw-decoder-instance+)
        ((= out 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 out :le) 24) +vdsw-struct-size+)
        ((/= (mem-read 32 (+ d #x18) :le) 0) +vdsw-api-fail+)
        ((= (mem-read 32 (+ d #x3C) :le) 0) +vdsw-input-queue-empty+)
        (t (let ((h (mem-read 32 (+ d #x38) :le)))
             (mem-write 64 (+ out 8) (mem-read 64 (+ d #x40 (* 8 h)) :le) :le)
             (mem-write 64 (+ out #x10) 0 :le)
             (mem-write 32 (+ d #x38) (mod (+ h 1) +vdsw-ring+) :le)
             (mem-write 32 (+ d #x3C) (- (mem-read 32 (+ d #x3C) :le) 1) :le)
             0))))
(defhle "libSceVdecsw" "sceVdecswTrySyncDecodeInput" :ret :i32 :args ((d :addr) (out :addr)) (vdsw-try-input d out))
;; [ANYPS5]: TrySyncDecodeInput until it is not pending; an input here is never pending
(defhle "libSceVdecsw" "sceVdecswSyncDecodeInput" :ret :i32 :args ((d :addr) (out :addr)) (vdsw-try-input d out))

(defhle "libSceVdecsw" "sceVdecswSetDecodeOutput" :ret :i32 :args ((d :addr) (fb :addr))
  (cond ((not (vdsw-dec-p d)) +vdsw-decoder-instance+)
        ((= fb 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 fb :le) 24) +vdsw-struct-size+)
        ((= (mem-read 64 (+ fb 8) :le) 0) +vdsw-frame-buffer-pointer+)
        ((/= (logand (mem-read 64 (+ fb 8) :le) 255) 0) +vdsw-frame-buffer-alignment+)
        ((< (mem-read 64 (+ fb #x10) :le) (mem-read 64 (+ d #x20) :le)) +vdsw-frame-buffer-size+)
        ((/= (mem-read 64 (+ d #x30) :le) 0) +vdsw-output-buffer-full+)
        (t (mem-write 64 (+ d #x28) (mem-read 64 (+ fb 8) :le) :le)
           (mem-write 64 (+ d #x30) (mem-read 64 (+ fb #x10) :le) :le)
           0)))

(defun vdsw-try-output (d out)
  (declare (type u64 d out))
  (cond ((not (vdsw-dec-p d)) +vdsw-decoder-instance+)
        ((= out 0) +vdsw-argument-pointer+)
        ((/= (mem-read 64 out :le) 56) +vdsw-struct-size+)
        ((= (mem-read 64 (+ d #x30) :le) 0) +vdsw-output-buffer-empty+)
        (t (say 1 "vdecsw: no video decoding: no picture comes (DECODE_PENDING)")
           +vdsw-decode-pending+)))
(defhle "libSceVdecsw" "sceVdecswTrySyncDecodeOutput" :ret :i32 :args ((d :addr) (out :addr)) (vdsw-try-output d out))
;; [ANYPS5] waits while TrySyncDecodeOutput is pending: no picture ever comes here, so the wait would
;; not end; it answers what TrySyncDecodeOutput answers
(defhle "libSceVdecsw" "sceVdecswSyncDecodeOutput" :ret :i32 :args ((d :addr) (out :addr)) (vdsw-try-output d out))

(defhle "libSceVdecsw" "sceVdecswFinalizeDecodeSequence" :ret :i32 :args ((d :addr))
  (if (vdsw-dec-p d) 0 +vdsw-decoder-instance+))

(defhle "libSceVdecsw" "sceVdecswResetDecoder" :ret :i32 :args ((d :addr))
  (if (vdsw-dec-p d)
      (progn (mem-write 64 (+ d #x28) 0 :le) (mem-write 64 (+ d #x30) 0 :le) (mem-write 64 (+ d #x38) 0 :le) 0)
      +vdsw-decoder-instance+))

;; (output info, first AvcPictureInfo, second): an output here is never valid
(defhle "libSceVdecsw" "sceVdecswGetAvcPictureInfo" :ret :i32 :args ((out :addr) (first :addr) (second :addr))
  (cond ((or (= out 0) (= first 0)) +vdsw-argument-pointer+)
        ((/= (mem-read 64 out :le) 56) +vdsw-struct-size+)
        ((or (= (mem-read 8 (+ out 8)) 0) (/= (mem-read 32 (+ out #xC) :le) 1) (= (mem-read 8 (+ out #xB)) 0))
         +vdsw-output-info+)
        (t +vdsw-output-info+)))

;; [ANYPS5]: an output of no picture gives no picture info, 0
(defhle "libSceVdecsw" "sceVdecswGetPictureInfo" :ret :i32 :args ((out :addr) (first :addr) (second :addr))
  (cond ((or (= out 0) (/= (logior (mem-read 64 out :le) 8) 56)) +vdsw-argument-pointer+)
        ((= (mem-read 8 (+ out #xB)) 0) 0)
        (t +vdsw-output-info+)))
(defhle "libSceVdecsw" "sceVdecswGetHevcPictureInfo" :ret :i32 :args ((out :addr) (picture :addr))
  (cond ((or (= out 0) (= picture 0)) +vdsw-argument-pointer+)
        ((= (mem-read 8 (+ out #xB)) 0) 0)
        (t +vdsw-output-info+)))
(defhle "libSceVdecsw" "sceVdecswGetVp9PictureInfo" :ret :i32 :args ((out :addr) (picture :addr))
  (cond ((or (= out 0) (= picture 0) (< (mem-read 64 picture :le) 8)) +vdsw-argument-pointer+)
        ((= (mem-read 8 (+ out #xB)) 0) 0)
        (t +vdsw-output-info+)))
(defhle "libSceVdecsw" "sceVdecswMapMemory" :ret :i32 :args ((d :addr) (mem :addr) (size :u64))
  (cond ((not (vdsw-dec-p d)) +vdsw-decoder-instance+)
        ((= mem 0) +vdsw-argument-pointer+)
        ((= size 0) +vdsw-memory-size+)
        (t 0)))
(defhle "libSceVdecsw" "sceVdecswQueryResourceInfo" :ret :i32 :args ((cfg :addr) (mem :addr))
  (let ((r (vdsw-check-config cfg)))
    (cond ((/= r 0) r)
          ((= mem 0) +vdsw-argument-pointer+)
          ((/= (mem-read 64 mem :le) 72) +vdsw-struct-size+)
          (t (mem-write 64 (+ mem 8) +vdsw-state+ :le)
             (mem-write 64 (+ mem #x18) 0 :le)
             (mem-write 64 (+ mem #x28) 0 :le)
             (mem-write 64 (+ mem #x38) (vdsw-frame-size cfg) :le)
             (mem-write 32 (+ mem #x40) 256 :le)
             (mem-write 32 (+ mem #x44) 0 :le)
             0))))
