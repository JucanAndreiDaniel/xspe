;;;; vdec2.lisp - libSceVideodec2: the video decoder (AVC, HEVC, VP9), made but giving no picture.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As AvPlayer (avplay.lisp) there is no video decoding: a compute queue
;;;; and a decoder are made, every access unit is taken and no frame comes
;;;; out (an output info valid 0, the frame buffer not accepted), so a
;;;; movie runs as one that shows nothing. The functions carry their
;;;; plain names (whose NIDs are the imported ones). The
;;;; structures, checks, sizes and error codes are KytyPS5's
;;;; src/libs/libVideoDec2.cpp [KYTYPS5] (AnyPS5's
;;;; core/libs/prx/libSceVideodec2 [ANYPS5] for the names):
;;;;
;;;;   ComputeMemoryInfo {u64 size 24, u64 cpu-gpu size #x8, void *cpu-gpu #x10}
;;;;   ComputeConfigInfo {u64 size 16, u16 pipe #x8 (0..4), u16 queue #xA (0..7), u8 check #xC,
;;;;                      u8 reserved #xD, u16 reserved #xE}
;;;;   DecoderConfigInfo {u64 size 72, u32 resource #x8 (1 compute), codec #xC, profile #x10,
;;;;                      level #x14, s32 width #x18, height #x1C, dpb frames #x20, u32 queue
;;;;                      depth #x24, void *compute queue #x28, u64 affinity #x30, s32 priority
;;;;                      #x38, u8 progressive #x3C, check #x3D, reserved #x3E #x3F, void *extra #x40}
;;;;   HevcExtraConfig   {u64 size 32, s32 tier, s8 luma depth #xC, s8 chroma depth #xD, ...}
;;;;   Vp9ExtraConfig    {u64 size 16, s8 bit depth #x8, ...}
;;;;   DecoderMemoryInfo {u64 size 72, cpu size #x8, *cpu #x10, gpu size #x18, *gpu #x20,
;;;;                      cpu-gpu size #x28, *cpu-gpu #x30, max frame buffer #x38, u32 align #x40}
;;;;   InputData         {u64 size 48, void *au #x8, u64 au size #x10, pts #x18, dts #x20, data #x28}
;;;;   FrameBuffer       {u64 size 32, void *buffer #x8, u64 buffer size #x10, u8 accepted #x18}
;;;;   OutputInfo        {u64 size 56 (or 48 without the last two), u8 valid #x8, error #x9,
;;;;                      pictures #xA, discarded #xB, u32 codec #xC, width #x10, pitch #x14,
;;;;                      height #x18, void *buffer #x20, u64 buffer size #x28, u32 format #x30,
;;;;                      pitch in bytes #x34}
;;;;
;;;; Codecs: 1 AVC, 974921 HEVC, 2382845 VP9. Memory: 16 MiB of each kind;
;;;; the compute queue's #x495300; a frame buffer the pitch (256-aligned;
;;;; twice the width for 10-bit HEVC Main10 / VP9 profile 2) by the height
;;;; (16-aligned, 64 for VP9) x 3/2, + 4096 (VP9 8192), 16 MiB with no size
;;;; given. A compute queue is its memory's address. A decoder is a block
;;;; of the library's (magic "VDC2", the codec), 32 at once.

(in-package :os.orbis)

(defconstant +vd2-error-api-fail+ #x811D0100)
(defconstant +vd2-error-struct-size+ #x811D0101)
(defconstant +vd2-error-argument-pointer+ #x811D0102)
(defconstant +vd2-error-decoder-instance+ #x811D0103)
(defconstant +vd2-error-memory-size+ #x811D0104)
(defconstant +vd2-error-memory-pointer+ #x811D0105)
(defconstant +vd2-error-frame-buffer-size+ #x811D0106)
(defconstant +vd2-error-frame-buffer-pointer+ #x811D0107)
(defconstant +vd2-error-access-unit-size+ #x811D010D)
(defconstant +vd2-error-access-unit-pointer+ #x811D010E)
(defconstant +vd2-error-compute-queue+ #x811D0110)
(defconstant +vd2-error-config-info+ #x811D0200)
(defconstant +vd2-error-compute-pipe-id+ #x811D0201)
(defconstant +vd2-error-compute-queue-id+ #x811D0202)
(defconstant +vd2-error-resource-type+ #x811D0203)
(defconstant +vd2-error-codec-type+ #x811D0204)
(defconstant +vd2-error-input-queue-depth+ #x811D0206)
(defconstant +vd2-error-dpb-frame-count+ #x811D0209)
(defconstant +vd2-error-frame-width-height+ #x811D020A)

(defconstant +vd2-avc+ 1)
(defconstant +vd2-hevc+ 974921)
(defconstant +vd2-vp9+ 2382845)
(defconstant +vd2-memory+ #x1000000)
(defconstant +vd2-compute-memory+ #x495300)
(defconstant +vd2-decoders+ 32)
(declaim (type (simple-array u64 (32)) *vd2-dec*))
(defparameter *vd2-dec* (make-array 32 :element-type 'u64 :initial-element 0))

(defun vd2-codec-p (c) (declare (type u64 c)) (or (= c +vd2-avc+) (= c +vd2-hevc+) (= c +vd2-vp9+)))
(defun vd2-s32 (p) "the s32 at P, sign-extended" (declare (type u64 p)) (sext 32 (mem-read 32 p :le)))

(defun vd2-check-config (cfg queue)
  "a decoder configuration's values (and its compute queue when QUEUE) -> 0 or the error"
  (declare (type u64 cfg) (type boolean queue))
  (let ((w (vd2-s32 (+ cfg #x18))) (h (vd2-s32 (+ cfg #x1C))) (dpb (vd2-s32 (+ cfg #x20))))
    (cond ((/= (mem-read 32 (+ cfg 8) :le) 1) +vd2-error-resource-type+)
          ((not (vd2-codec-p (mem-read 32 (+ cfg #xC) :le))) +vd2-error-codec-type+)
          ((/= (mem-read 16 (+ cfg #x3E) :le) 0) +vd2-error-config-info+)
          ((= (mem-read 32 (+ cfg #x24) :le) 0) +vd2-error-input-queue-depth+)
          ((or (< dpb -1) (= dpb 0)) +vd2-error-dpb-frame-count+)
          ((or (< w -1) (< h -1) (= w 0) (= h 0)) +vd2-error-frame-width-height+)
          ((and queue (= (mem-read 64 (+ cfg #x28) :le) 0)) +vd2-error-compute-queue+)
          (t 0))))

(defun vd2-ten-bit-p (cfg)
  "a configuration's output of 16 bits a sample"
  (declare (type u64 cfg))
  (let ((codec (mem-read 32 (+ cfg #xC) :le)) (profile (mem-read 32 (+ cfg #x10) :le))
        (extra (mem-read 64 (+ cfg #x40) :le)))
    (cond ((= codec +vd2-vp9+) (if (/= extra 0) (> (sext 8 (mem-read 8 (+ extra 8))) 8) (= profile 2)))
          ((and (= codec +vd2-hevc+) (= profile 2))
           (or (= extra 0) (/= (mem-read 8 (+ extra #xC)) 8) (/= (mem-read 8 (+ extra #xD)) 8)))
          (t nil))))

(defun vd2-frame-size (cfg)
  "a configuration's frame buffer bytes"
  (declare (type u64 cfg))
  (let ((w (vd2-s32 (+ cfg #x18))) (h (vd2-s32 (+ cfg #x1C))) (vp9 (= (mem-read 32 (+ cfg #xC) :le) +vd2-vp9+)))
    (if (or (<= w 0) (<= h 0))
        +vd2-memory+
        (let ((pitch (logand (+ (if (vd2-ten-bit-p cfg) (* 2 w) w) 255) (lognot 255)))
              (rows (if vp9 (logand (+ h 63) (lognot 63)) (logand (+ h 15) (lognot 15)))))
          (+ (floor (* pitch rows 3) 2) (if vp9 8192 4096))))))

(defun vd2-find (d)
  "a decoder's slot -> 0..31, 32 when D is none"
  (declare (type u64 d))
  (let ((s +vd2-decoders+))
    (dotimes (i +vd2-decoders+) (when (and (= s +vd2-decoders+) (/= d 0) (= (aref *vd2-dec* i) d)) (setq s i)))
    s))

;; QueryComputeMemoryInfo (info)
(defhle "libSceVideodec2" "sceVideodec2QueryComputeMemoryInfo" :ret :i32 :args ((info :addr))
  (cond ((= info 0) +vd2-error-argument-pointer+)
        ((/= (mem-read 64 info :le) 24) +vd2-error-struct-size+)
        (t (mem-write 64 (+ info 8) +vd2-compute-memory+ :le) (mem-write 64 (+ info 16) 0 :le) 0)))

;; AllocateComputeQueue (config memory *queue)
(defhle "libSceVideodec2" "sceVideodec2AllocateComputeQueue" :ret :i32 :args ((cfg :addr) (mem :addr) (queue :addr))
  (cond ((or (= cfg 0) (= mem 0) (= queue 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 cfg :le) 16) (/= (mem-read 64 mem :le) 24)) +vd2-error-struct-size+)
        ((or (/= (mem-read 8 (+ cfg #xD)) 0) (/= (mem-read 16 (+ cfg #xE) :le) 0)) +vd2-error-config-info+)
        ((> (mem-read 16 (+ cfg 8) :le) 4) +vd2-error-compute-pipe-id+)
        ((> (mem-read 16 (+ cfg #xA) :le) 7) +vd2-error-compute-queue-id+)
        ((< (mem-read 64 (+ mem 8) :le) +vd2-compute-memory+) +vd2-error-memory-size+)
        ((= (mem-read 64 (+ mem 16) :le) 0) +vd2-error-memory-pointer+)
        (t (mem-write 64 queue (mem-read 64 (+ mem 16) :le) :le) 0)))

;; ReleaseComputeQueue (queue)
(defhle "libSceVideodec2" "sceVideodec2ReleaseComputeQueue" :ret :i32 :args ((queue :u64)) (if (= queue 0) +vd2-error-compute-queue-id+ 0))

;; QueryDecoderMemoryInfo (config memory)
(defun vd2-query (cfg mem)
  (declare (type u64 cfg mem))
  (cond ((or (= cfg 0) (= mem 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 cfg :le) 72) (/= (mem-read 64 mem :le) 72)) +vd2-error-struct-size+)
        (t (let ((r (vd2-check-config cfg nil)))
             (when (= r 0)
               (dotimes (k 3)
                 (mem-write 64 (+ mem 8 (* 16 k)) +vd2-memory+ :le)
                 (mem-write 64 (+ mem 16 (* 16 k)) 0 :le))
               (mem-write 64 (+ mem #x38) (vd2-frame-size cfg) :le)
               (mem-write 32 (+ mem #x40) #x100 :le)
               (mem-write 32 (+ mem #x44) 0 :le))
             r))))

;; CreateDecoder (config memory *decoder)
(defun vd2-create (cfg mem dec)
  (declare (type u64 cfg mem dec))
  (cond ((or (= cfg 0) (= mem 0) (= dec 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 cfg :le) 72) (/= (mem-read 64 mem :le) 72)) +vd2-error-struct-size+)
        (t (let ((r (vd2-check-config cfg t)))
             (cond ((/= r 0) r)
                   ((or (< (mem-read 64 (+ mem 8) :le) +vd2-memory+) (< (mem-read 64 (+ mem #x18) :le) +vd2-memory+)
                        (< (mem-read 64 (+ mem #x28) :le) +vd2-memory+)
                        (< (mem-read 64 (+ mem #x38) :le) (vd2-frame-size cfg)))
                    +vd2-error-memory-size+)
                   ((or (= (mem-read 64 (+ mem #x10) :le) 0) (= (mem-read 64 (+ mem #x20) :le) 0)
                        (= (mem-read 64 (+ mem #x30) :le) 0))
                    +vd2-error-memory-pointer+)
                   (t (let ((s (vd2-find 0)))
                        (dotimes (i +vd2-decoders+) (when (and (= s +vd2-decoders+) (= (aref *vd2-dec* i) 0)) (setq s i)))
                        (if (= s +vd2-decoders+)
                            +vd2-error-api-fail+
                            (let ((d (kmem-alloc 32 16)))
                              (mem-write 32 d #x32434456 :le)                 ; "VDC2"
                              (mem-write 32 (+ d 4) (mem-read 32 (+ cfg #xC) :le) :le)
                              (setf (aref *vd2-dec* s) d)
                              (mem-write 64 dec d :le)
                              0)))))))))

;; the HEVC forms are the same calls ([ANYPS5] Export.cpp)
(defhle "libSceVideodec2" "sceVideodec2QueryDecoderMemoryInfo" :ret :i32 :args ((cfg :addr) (mem :addr)) (vd2-query cfg mem))
(defhle "libSceVideodec2" "sceVideodec2QueryHevcDecoderMemoryInfo" :ret :i32 :args ((cfg :addr) (mem :addr))
  (vd2-query cfg mem))
(defhle "libSceVideodec2" "sceVideodec2CreateDecoder" :ret :i32 :args ((cfg :addr) (mem :addr) (dec :addr)) (vd2-create cfg mem dec))
(defhle "libSceVideodec2" "sceVideodec2CreateHevcDecoder" :ret :i32 :args ((cfg :addr) (mem :addr) (dec :addr))
  (vd2-create cfg mem dec))

;; MapMemory (decoder memory size) [ANYPS5]: checked, nothing to map
(defhle "libSceVideodec2" "sceVideodec2MapMemory" :ret :i32 :args ((dec :u64) (mem :addr) (size :u64))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((= mem 0) +vd2-error-argument-pointer+)
        ((= size 0) +vd2-error-memory-size+)
        (t 0)))

;; DeleteDecoder (decoder)
(defhle "libSceVideodec2" "sceVideodec2DeleteDecoder" :ret :i32 :args ((dec :u64))
  (let ((s (vd2-find dec)))
    (if (= s +vd2-decoders+)
        +vd2-error-decoder-instance+
        (progn (setf (aref *vd2-dec* s) 0) (kmem-free dec 32 0) 0))))

(defun vd2-output-size-p (n) (declare (type u64 n)) (or (= n 56) (= n 48)))

(defun vd2-check-frame (fb)
  "a frame buffer's buffer -> 0 or the error"
  (declare (type u64 fb))
  (cond ((= (mem-read 64 (+ fb 16) :le) 0) +vd2-error-frame-buffer-size+)
        ((= (mem-read 64 (+ fb 8) :le) 0) +vd2-error-frame-buffer-pointer+)
        (t 0)))

(defun vd2-no-picture (dec fb out)
  "the output of no picture: FB not accepted, OUT not valid, its buffer FB's"
  (declare (type u64 dec fb out))
  (mem-write 8 (+ fb #x18) 0)
  (mem-write 32 (+ out 8) 0 :le)
  (mem-write 32 (+ out #xC) (mem-read 32 (+ dec 4) :le) :le)
  (mem-write 32 (+ out #x10) 0 :le)
  (mem-write 64 (+ out #x14) 0 :le)
  (mem-write 64 (+ out #x20) (mem-read 64 (+ fb 8) :le) :le)
  (mem-write 64 (+ out #x28) (mem-read 64 (+ fb 16) :le) :le)
  (when (= (mem-read 64 out :le) 56) (mem-write 64 (+ out #x30) 0 :le))
  0)

;; Decode (decoder input frame-buffer output-info): the unit taken, no picture
(defhle "libSceVideodec2" "sceVideodec2Decode" :ret :i32 :args ((dec :u64) (in :addr) (fb :addr) (out :addr))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((or (= in 0) (= fb 0) (= out 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 in :le) 48) (/= (mem-read 64 fb :le) 32) (not (vd2-output-size-p (mem-read 64 out :le))))
         +vd2-error-struct-size+)
        ((= (mem-read 64 (+ in #x10) :le) 0) +vd2-error-access-unit-size+)
        ((= (mem-read 64 (+ in 8) :le) 0) +vd2-error-access-unit-pointer+)
        (t (let ((r (vd2-check-frame fb))) (if (/= r 0) r (vd2-no-picture dec fb out))))))

;; Flush (decoder frame-buffer output-info): nothing held, no picture
(defhle "libSceVideodec2" "sceVideodec2Flush" :ret :i32 :args ((dec :u64) (fb :addr) (out :addr))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((or (= fb 0) (= out 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 fb :le) 32) (not (vd2-output-size-p (mem-read 64 out :le)))) +vd2-error-struct-size+)
        (t (let ((r (vd2-check-frame fb))) (if (/= r 0) r (vd2-no-picture dec fb out))))))

;; Reset (decoder)
(defhle "libSceVideodec2" "sceVideodec2Reset" :ret :i32 :args ((dec :u64))
  (if (= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+ 0))

;; GetPictureInfo (output-info, first picture info, second): [KYTYPS5] exports it under two NIDs
;; (GetPictureInfo and GetAvcPictureInfo). An
;; output here is never valid (no picture is decoded): OUTPUT_INFO past the checks
(defconstant +vd2-error-output-info+ #x811D010F)
(defun vd2-picture-info (out first)
  (declare (type u64 out first))
  (cond ((or (= out 0) (= first 0)) +vd2-error-argument-pointer+)
        ((not (vd2-output-size-p (mem-read 64 out :le))) +vd2-error-struct-size+)
        (t +vd2-error-output-info+)))
(defhle "libSceVideodec2" "sceVideodec2GetPictureInfo" :ret :i32 :args ((out :addr) (first :addr) (second :addr))
  (vd2-picture-info out first))
(defhle "libSceVideodec2" "sceVideodec2GetAvcPictureInfo" :ret :i32 :args ((out :addr) (first :addr) (second :addr))
  (vd2-picture-info out first))
(defhle "libSceVideodec2" "sceVideodec2CreateAvcPictureInfos" :ret :i32 :args ((out :addr) (first :addr) (second :addr))
  (vd2-picture-info out first))
(defhle "libSceVideodec2" "sceVideodec2GetHevcPictureInfo" :ret :i32 :args ((out :addr) (picture :addr))
  (vd2-picture-info out picture))
(defhle "libSceVideodec2" "sceVideodec2GetVp9PictureInfo" :ret :i32 :args ((out :addr) (picture :addr))
  (vd2-picture-info out picture))

;; PS4 / extended Videodec2 aliases and library lifecycle ([SHADPS4] [ANYPS5])
(declaim (type u32 *vd2-lib-init*))
(defparameter *vd2-lib-init* 0)

(defhle "libSceVideodec2" "sceVideodec2CreateComputeQueue" :ret :i32 :args ((cfg :addr) (mem :addr) (queue :addr))
  (cond ((or (= cfg 0) (= mem 0) (= queue 0)) +vd2-error-argument-pointer+)
        ((or (/= (mem-read 64 cfg :le) 16) (/= (mem-read 64 mem :le) 24)) +vd2-error-struct-size+)
        ((or (/= (mem-read 8 (+ cfg #xD)) 0) (/= (mem-read 16 (+ cfg #xE) :le) 0)) +vd2-error-config-info+)
        ((> (mem-read 16 (+ cfg 8) :le) 4) +vd2-error-compute-pipe-id+)
        ((> (mem-read 16 (+ cfg #xA) :le) 7) +vd2-error-compute-queue-id+)
        ((< (mem-read 64 (+ mem 8) :le) +vd2-compute-memory+) +vd2-error-memory-size+)
        ((= (mem-read 64 (+ mem 16) :le) 0) +vd2-error-memory-pointer+)
        (t (mem-write 64 queue (mem-read 64 (+ mem 16) :le) :le) 0)))
(defhle "libSceVideodec2" "sceVideodec2DeleteComputeQueue" :ret :i32 :args ((queue :u64))
  (if (= queue 0) +vd2-error-compute-queue-id+ 0))
(defhle "libSceVideodec2" "sceVideodec2CreateDecoderBid" :ret :i32 :args ((bid :u32) (config :addr) (memory :addr) (handle :addr))
  (vd2-create config memory handle))
(defhle "libSceVideodec2" "sceVideodec2InitLibrary" :ret :i32 :args () (setq *vd2-lib-init* 1) 0)
(defhle "libSceVideodec2" "sceVideodec2TermLibrary" :ret :i32 :args () (setq *vd2-lib-init* 0) 0)
(defhle "libSceVideodec2" "sceVideodec2QueryLibraryInfo" :ret :i32 :args ((info :addr))
  (if (= info 0) +vd2-error-argument-pointer+ (progn (mem-write 64 info 1 :le) 0)))
(defhle "libSceVideodec2" "sceVideodec2QueryDecoderInfo" :ret :i32 :args ((dec :u64) (info :addr))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((= info 0) +vd2-error-argument-pointer+)
        (t (mem-write 32 info (mem-read 32 (+ dec 4) :le) :le) 0)))
(defhle "libSceVideodec2" "sceVideodec2MapDirectMemory" :ret :i32 :args ((a0 :addr) (a1 :addr))
  (if (or (= a0 0) (= a1 0)) +vd2-error-argument-pointer+ 0))
(defun vd2-preset-cfg (cfg codec)
  (declare (type u64 cfg codec))
  (if (= cfg 0)
      +vd2-error-argument-pointer+
      (progn (dotimes (i 9) (mem-write 64 (+ cfg (* 8 i)) 0 :le))
             (mem-write 64 cfg 72 :le)
             (mem-write 32 (+ cfg 8) 1 :le)
             (mem-write 32 (+ cfg #xC) codec :le)
             (mem-write 32 (+ cfg #x18) 1920 :le)
             (mem-write 32 (+ cfg #x1C) 1080 :le)
             (mem-write 32 (+ cfg #x20) 4 :le)
             (mem-write 32 (+ cfg #x24) 4 :le)
             0)))
(defhle "libSceVideodec2" "sceVideodec2PresetDecoderConfigInfo" :ret :i32 :args ((cfg :addr)) (vd2-preset-cfg cfg +vd2-avc+))
(defhle "libSceVideodec2" "sceVideodec2PresetDecoderConfigInfoAvc" :ret :i32 :args ((cfg :addr)) (vd2-preset-cfg cfg +vd2-avc+))
(defhle "libSceVideodec2" "sceVideodec2PresetDecoderConfigInfoHevc" :ret :i32 :args ((cfg :addr)) (vd2-preset-cfg cfg +vd2-hevc+))
(defhle "libSceVideodec2" "sceVideodec2PresetDecoderConfigInfoVp9" :ret :i32 :args ((cfg :addr)) (vd2-preset-cfg cfg +vd2-vp9+))
(defhle "libSceVideodec2" "sceVideodec2DecodeFirstSlice" :ret :i32 :args ((dec :u64) (in :addr) (fb :addr) (out :addr))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((or (= in 0) (= fb 0) (= out 0)) +vd2-error-argument-pointer+)
        (t (vd2-no-picture dec fb out))))
(defhle "libSceVideodec2" "sceVideodec2DecodeNextSlice" :ret :i32 :args ((dec :u64) (in :addr) (fb :addr) (out :addr))
  (cond ((= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+)
        ((or (= in 0) (= fb 0) (= out 0)) +vd2-error-argument-pointer+)
        (t (vd2-no-picture dec fb out))))
(defhle "libSceVideodec2" "sceVideodec2SyncAllSlice" :ret :i32 :args ((dec :u64))
  (if (= (vd2-find dec) +vd2-decoders+) +vd2-error-decoder-instance+ 0))

;;; ---- libSceVideodec (PS4 v1 API, [SHADPS4]) ----------------------------------------------------
(defconstant +vd1-error-arg+ #x80620001)
(defconstant +vd1-error-handle+ #x80620002)
(defconstant +vd1-decoders+ 16)
(declaim (type (simple-array u64 (16)) *vd1-dec*))
(defparameter *vd1-dec* (make-array 16 :element-type 'u64 :initial-element 0))

(defun vd1-find (d)
  (declare (type u64 d))
  (let ((s +vd1-decoders+))
    (dotimes (i +vd1-decoders+) (when (and (= s +vd1-decoders+) (/= d 0) (= (aref *vd1-dec* i) d)) (setq s i)))
    s))

(defhle "libSceVideodec" "sceVideodecQueryResourceInfo" :ret :i32 :args ((config :addr) (resource :addr))
  (if (or (= config 0) (= resource 0))
      +vd1-error-arg+
      (progn (mem-write 64 (+ resource 8) +vd2-memory+ :le)
             (mem-write 64 (+ resource 24) +vd2-memory+ :le)
             (mem-write 64 (+ resource 40) +vd2-memory+ :le)
             0)))

(defhle "libSceVideodec" "sceVideodecCreateDecoder" :ret :i32 :args ((config :addr) (resource :addr) (ctrl :addr))
  (cond ((or (= config 0) (= resource 0) (= ctrl 0)) +vd1-error-arg+)
        (t (let ((s +vd1-decoders+))
             (dotimes (i +vd1-decoders+) (when (and (= s +vd1-decoders+) (= (aref *vd1-dec* i) 0)) (setq s i)))
             (if (= s +vd1-decoders+)
                 +vd2-error-api-fail+
                 (let ((d (kmem-alloc 32 16)))
                   (mem-write 32 d #x31434456 :le) ; "VDC1"
                   (setf (aref *vd1-dec* s) d)
                   (mem-write 64 ctrl d :le)
                   0))))))

(defhle "libSceVideodec" "sceVideodecDeleteDecoder" :ret :i32 :args ((ctrl :addr))
  (let ((s (vd1-find ctrl)))
    (if (= s +vd1-decoders+)
        +vd1-error-handle+
        (progn (setf (aref *vd1-dec* s) 0) (kmem-free ctrl 32 0) 0))))

(defhle "libSceVideodec" "sceVideodecDecode" :ret :i32 :args ((ctrl :addr) (input :addr) (frame-buffer :addr) (picture :addr))
  (cond ((= (vd1-find ctrl) +vd1-decoders+) +vd1-error-handle+)
        ((or (= input 0) (= frame-buffer 0) (= picture 0)) +vd1-error-arg+)
        (t (mem-write 8 (+ frame-buffer #x18) 0)
           (mem-write 32 (+ picture 8) 0 :le)
           0)))

(defhle "libSceVideodec" "sceVideodecFlush" :ret :i32 :args ((ctrl :addr) (frame-buffer :addr) (picture :addr))
  (cond ((= (vd1-find ctrl) +vd1-decoders+) +vd1-error-handle+)
        ((or (= frame-buffer 0) (= picture 0)) +vd1-error-arg+)
        (t (mem-write 8 (+ frame-buffer #x18) 0)
           (mem-write 32 (+ picture 8) 0 :le)
           0)))

(defhle "libSceVideodec" "sceVideodecReset" :ret :i32 :args ((ctrl :addr))
  (if (= (vd1-find ctrl) +vd1-decoders+) +vd1-error-handle+ 0))

(defhle "libSceVideodec" "sceVideodecMapMemory" :ret :i32 :args ((ctrl :addr) (memory :addr))
  (cond ((= (vd1-find ctrl) +vd1-decoders+) +vd1-error-handle+)
        ((= memory 0) +vd1-error-arg+)
        (t 0)))
