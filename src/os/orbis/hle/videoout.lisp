;;;; videoout.lisp - libSceVideoOut's HLE: the main port, its buffers, flips, vblanks and their events.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PS4's and the PS5's library alike (the PS5's own functions are
;;;; src/sys/ps5/hle/videoout.lisp's). One port (the main bus, handle 1) at
;;;; 1920 x 1080, 59.94 Hz. Buffers and flips go to the Orbis display
;;;; (src/os/orbis/display.lisp; the machine's display shows them),
;;;; which queues a flip and does it at a vblank (1/60 s of the guest's
;;;; clock); the flip's event (ident 6, filter VideoOut, data: the flip
;;;; argument << 16) at that vblank, and each vblank's event (ident 7), are
;;;; triggered on the event queues that asked for them
;;;; (src/os/orbis/hle/equeue.lisp). Waiting for a vblank moves the
;;;; guest's clock to it.
;;;;
;;;; Structures (SceVideoOutBufferAttribute, FlipStatus, VblankStatus,
;;;; ResolutionStatus), names, NIDs and error codes as shadPS4's
;;;; src/core/libraries/videoout/{video_out,buffer,driver}.{h,cpp} declare
;;;; them [SHADPS4].

(in-package :os.orbis)

(defconstant +vo-handle+ 1)
(defconstant +vo-error-invalid-value+ #x80290001)
(defconstant +vo-error-invalid-address+ #x80290002)
(defconstant +vo-error-invalid-event+ #x80290009)
(defconstant +vo-error-invalid-handle+ #x8029000B)
(defconstant +vo-flip-ident+ 6)
(defconstant +vo-vblank-ident+ 7)
(defconstant +vo-disp-pos-ident+ 12)
(defconstant +vo-filter+ #xFFF3)            ; -13

(declaim (type u32 *vo-groups* *vo-margin-top* *vo-margin-bottom* *vo-cursor-on* *vo-config-mode*
               *vo-blank-resume* *vo-disp-pos*)
         (type u64 *vo-cursor-addr*)
         (type (simple-array u8 (4)) *vo-group-used*))
(defparameter *vo-groups* 0)
(defparameter *vo-margin-top* 0)
(defparameter *vo-margin-bottom* 0)
(defparameter *vo-cursor-on* 0)
(defparameter *vo-cursor-addr* 0)
(defparameter *vo-config-mode* 0)
(defparameter *vo-blank-resume* 0)
(defparameter *vo-disp-pos* 0)
(defparameter *vo-group-used* (make-array 4 :element-type 'u8 :initial-element 0))

(defhle "libSceVideoOut" "sceVideoOutOpen" :ret :i32 :args ((user :i32) (bus :i32) (index :i32) (param :addr))
  (if (= bus 0) +vo-handle+ #x80290002))
(defhle "libSceVideoOut" "sceVideoOutClose" :ret :i32 :args ((handle :i32)) 0)

;; (*attr format tiling aspect width height [stack] pitch): SceVideoOutBufferAttribute {u32 format;
;; s32 tiling; s32 aspect; u32 width, height, pitch; u32 option, reserved0; u64 reserved1}
(defhle "libSceVideoOut" "sceVideoOutSetBufferAttribute" :ret :void :args ((attr :addr) (format :u32) (tiling :u32) (aspect :u32) (width :u32) (height :u32) (pitch-in-pixel :u32))
  (mem-write 32 attr format :le) (mem-write 32 (+ attr 4) tiling :le) (mem-write 32 (+ attr 8) aspect :le)
  (mem-write 32 (+ attr 12) width :le) (mem-write 32 (+ attr 16) height :le)
  (mem-write 32 (+ attr 20) (stack-arg 0) :le) (mem-write 32 (+ attr 24) 0 :le)
  (mem-write 32 (+ attr 28) 0 :le) (mem-write 64 (+ attr 32) 0 :le)
  0)

;; (handle start *addresses count *attr) -> the attribute group's index
(defhle "libSceVideoOut" "sceVideoOutRegisterBuffers" :ret :i32 :args ((handle :i32) (start :i32) (addresses :addr) (count :i32) (attr :addr))
  (if (/= handle +vo-handle+)
      +vo-error-invalid-handle+
      (progn
        (dotimes (i (min count 16))
          (let ((a (mem-read 64 (+ addresses (* 8 i)) :le)))
            (display-register (wrap 32 (+ start i)) (wrap 32 a) (mem-read 32 attr :le) (mem-read 32 (+ attr 4) :le)
                              (mem-read 32 (+ attr 12) :le) (mem-read 32 (+ attr 16) :le)
                              (mem-read 32 (+ attr 20) :le))
            (say 1 "videoout: buffer " (udec (+ start i)) " at " (hex a 8) " " (udec (mem-read 32 (+ attr 12) :le))
                 "x" (udec (mem-read 32 (+ attr 16) :le)) " format " (hex (mem-read 32 attr :le) 8)
                 " tiling " (udec (mem-read 32 (+ attr 4) :le)))))
        (let ((g *vo-groups*))
          (setf (aref *vo-group-used* (min 3 g)) 1)
          (setq *vo-groups* (min 3 (+ g 1)))
          g))))
(defhle "libSceVideoOut" "sceVideoOutUnregisterBuffers" :ret :i32 :args ((handle :i32) (group :i32))
  (let ((g (wrap 32 group)))
    (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
          ((>= g 4) +vo-error-invalid-value+)
          (t (setf (aref *vo-group-used* g) 0) 0))))
(defhle "libSceVideoOut" "sceVideoOutSetFlipRate" :ret :i32 :args ((handle :i32) (rate :i32))
  (if (> rate 2) #x80290010 (progn (setq *dsp-rate* (wrap 32 rate)) 0)))       ; 60, 30, 20 Hz
(defhle "libSceVideoOut" "sceVideoOutSetWindowModeMargins" :ret :i32 :args ((handle :i32) (top :i32) (bottom :i32))
  (if (/= (wrap 32 handle) +vo-handle+)
      +vo-error-invalid-handle+
      (progn (setq *vo-margin-top* (wrap 32 top) *vo-margin-bottom* (wrap 32 bottom)) 0)))
(defhle "libSceVideoOut" "sceVideoOutAdjustColor" :ret :i32 :args ((handle :i32) (settings :addr))
  (cond ((= settings 0) +vo-error-invalid-address+)
        ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        (t 0)))
;; (SceVideoOutColorSettings *settings, const float gamma[3]) ([SHADPS4] video_out.cpp):
;; copies 3 f32 gamma components (R, G, B) into settings[0..12]
(defhle "libSceVideoOut" "sceVideoOutColorSettingsSetGamma" :ret :i32 :args ((settings :addr) (gamma :addr))
  (cond ((or (= settings 0) (= gamma 0)) +vo-error-invalid-address+)
        (t (dotimes (i 3)
             (let ((g (mem-read 32 (+ gamma (* 4 i)) :le)))
               (mem-write 32 (+ settings (* 4 i)) (if (= g 0) #x3F800000 g) :le)))
           0)))
(defhle "libSceVideoOut" "sceVideoOutGetDeviceCapabilityInfo" :ret :u64 :args ((handle :u64) (info :u64))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (mem-write 64 info 0 :le) 0)))

(defhle "libSceVideoOut" "sceVideoOutAddFlipEvent" :ret :i32 :args ((eq :i64) (handle :i32) (udata :addr))
  (equeue-add eq +vo-flip-ident+ +vo-filter+ #x21 udata))     ; EV_ADD | EV_CLEAR
(defhle "libSceVideoOut" "sceVideoOutAddVblankEvent" :ret :i32 :args ((eq :i64) (handle :i32) (udata :addr))
  (equeue-add eq +vo-vblank-ident+ +vo-filter+ #x21 udata))
(defhle "libSceVideoOut" "sceVideoOutDeleteFlipEvent" :ret :i32 :args ((eq :i64) (handle :i32))
  (equeue-delete eq +vo-flip-ident+ +vo-filter+))
(defhle "libSceVideoOut" "sceVideoOutDeleteVblankEvent" :ret :i32 :args ((eq :i64) (handle :i32))
  (equeue-delete eq +vo-vblank-ident+ +vo-filter+))

(defun vo-flip (index arg)
  "flip to buffer INDEX with argument ARG at a coming vblank (its event then: display-tick)"
  (declare (type u64 index arg))
  (display-queue-flip (wrap 32 index) arg)
  0)

;; (handle index mode arg)
(defhle "libSceVideoOut" "sceVideoOutSubmitFlip" :ret :i32 :args ((handle :i32) (index :i32) (mode :i32) (arg :i64))
  (if (/= handle +vo-handle+) +vo-error-invalid-handle+ (vo-flip index arg)))

;; FlipStatus {u64 count, process_time, tsc; s64 flip_arg; u64 submit_tsc, reserved0;
;;             s32 gc_queue_num, flip_pending_num, current_buffer; u32 reserved1}
(defhle "libSceVideoOut" "sceVideoOutGetFlipStatus" :ret :i32 :args ((handle :i32) (status :addr))
  (mem-write 64 status *dsp-flips* :le) (mem-write 64 (+ status 8) (floor *cpu-insns* 1600) :le)
  (mem-write 64 (+ status 16) *cpu-insns* :le) (mem-write 64 (+ status 24) *dsp-flip-arg* :le)
  (mem-write 64 (+ status 32) *cpu-insns* :le) (mem-write 64 (+ status 40) 0 :le)
  (mem-write 32 (+ status 48) 0 :le) (mem-write 32 (+ status 52) *dsp-q-count* :le)
  (mem-write 32 (+ status 56) *dsp-current* :le) (mem-write 32 (+ status 60) 0 :le)
  0)
(defhle "libSceVideoOut" "sceVideoOutIsFlipPending" :ret :i32 :args ((handle :i32)) *dsp-q-count*)

;; VblankStatus {u64 count, process_time, tsc, reserved; u8 flags}
(defhle "libSceVideoOut" "sceVideoOutGetVblankStatus" :ret :i32 :args ((handle :i32) (status :addr))
  (mem-write 64 status *dsp-vblanks* :le) (mem-write 64 (+ status 8) (floor *cpu-insns* 1600) :le)
  (mem-write 64 (+ status 16) *cpu-insns* :le) (mem-write 64 (+ status 24) 0 :le)
  (mem-write 8 (+ status 32) 0 :le)
  0)
(defhle "libSceVideoOut" "sceVideoOutWaitVblank" :ret :i32 :args ((handle :i32))
  (setq *cpu-insns* (max *cpu-insns* *dsp-next-vblank*))
  (display-tick)
  0)

;; ResolutionStatus {s32 full_width, full_height, pane_width, pane_height; u64 refresh_rate;
;;                   f32 screen_size_in_inch; u16 flags, reserved0; u32 reserved1[3]}
(defhle "libSceVideoOut" "sceVideoOutGetResolutionStatus" :ret :i32 :args ((handle :i32) (status :addr))
  (mem-write 32 status 1920 :le) (mem-write 32 (+ status 4) 1080 :le)
  (mem-write 32 (+ status 8) 1920 :le) (mem-write 32 (+ status 12) 1080 :le)
  (mem-write 64 (+ status 16) 3 :le)                  ; 59.94 Hz
  (mem-write 32 (+ status 24) #x42480000 :le)         ; 50.0 inches
  (mem-write 32 (+ status 28) 0 :le) (mem-write 64 (+ status 32) 0 :le) (mem-write 32 (+ status 40) 0 :le)
  0)

;; (handle *label_addr) -> the number of labels
(defhle "libSceVideoOut" "sceVideoOutGetBufferLabelAddress" :ret :i32 :args ((handle :i32) (out :addr))
  (mem-write 64 out +display-labels+ :le)
  16)

(defhle "libSceVideoOut" "sceVideoOutGetEventId" :ret :i32 :args ((ev :addr))
  (if (/= (mem-read 16 (+ ev 8) :le) +vo-filter+)
      +vo-error-invalid-event+
      (case (mem-read 64 ev :le) (6 0) (7 1) (otherwise +vo-error-invalid-event+))))
(defhle "libSceVideoOut" "sceVideoOutGetEventData" :ret :i32 :args ((ev :addr) (out :addr))
  (if (/= (mem-read 16 (+ ev 8) :le) +vo-filter+)
      +vo-error-invalid-event+
      (let ((d (mem-read 64 (+ ev 16) :le)))
        (mem-write 64 out (if (logbitp 63 d) (logior (ash d -16) #xFFFF000000000000) (ash d -16)) :le)
        0)))
(defhle "libSceVideoOut" "sceVideoOutGetEventCount" :ret :i32 :args ((ev :addr))
  (if (/= (mem-read 16 (+ ev 8) :le) +vo-filter+)
      +vo-error-invalid-event+
      (ldb (byte 4 12) (mem-read 64 (+ ev 16) :le))))
(defhle "libSceVideoOut" "sceVideoOutSetEventData" :ret :i32 :args ((ev :addr) (id :i32) (data :i64))
  (if (= ev 0)
      +vo-error-invalid-address+
      (let ((ident (case (wrap 32 id) (0 +vo-flip-ident+) (1 +vo-vblank-ident+) (otherwise (wrap 32 id)))))
        (mem-write 64 ev ident :le)
        (mem-write 16 (+ ev 8) +vo-filter+ :le)
        (mem-write 64 (+ ev 16) (wrap 64 (ash data 16)) :le)
        0)))

;; Mode {u32 size; u8 encoding, range, colorimetry, depth; u64 refresh_rate, resolution; u8 reserved[8]}:
;; "any" is every byte all ones but the size [SHADPS4] (video_out.cpp)
(defhle "libSceVideoOut" "sceVideoOutModeSetAny_" :ret :void :args ((mode :addr) (size :u32))
  (dotimes (i (min size 64)) (mem-write 8 (+ mode i) #xFF :le))
  (mem-write 32 mode size :le)
  0)
;; (handle reserved *mode *options size-mode size-options): the one port takes any mode (SDR)
(defhle "libSceVideoOut" "sceVideoOutConfigureOutputMode_" :ret :i32 :args ((handle :i32) (reserved :u32) (mode :addr) (options :u64) (unused :u64) (size :u32))
  (cond ((/= handle +vo-handle+) +vo-error-invalid-handle+)
        ((/= reserved 0) #x80290001)
        (t 0)))

;;; ---- additional libSceVideoOut exports ([SHADPS4] [KYTYPS5] [ANYPS5]) ----------------------------
;;; PS5-only real defhle implementations live in src/sys/ps5/hle/videoout.lisp and vout2.lisp;
;;; these exports are shared across PS4 and PS5 and do not duplicate them.

(defhle "libSceVideoOut" "sceVideoOutCurveAdjustGamma_" :ret :i32 :args ((handle :i32) (settings :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= settings 0) +vo-error-invalid-address+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutSetToneMap_" :ret :i32 :args ((handle :i32) (param :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= param 0) +vo-error-invalid-address+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutAdjustColor2_" :ret :i32 :args ((handle :i32) (settings :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= settings 0) +vo-error-invalid-address+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutSetGamutMetadata_" :ret :i32 :args ((handle :i32) (meta :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= meta 0) +vo-error-invalid-address+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutConfigureOptionsInitialize_" :ret :i32 :args ((opts :addr) (size :u32))
  (if (= opts 0)
      +vo-error-invalid-address+
      (progn (dotimes (i (min (wrap 32 size) 128)) (mem-write 8 (+ opts i) 0)) 0)))
(defhle "libSceVideoOut" "sceVideoOutConfigureOutputModeEx_" :ret :i32
    :args ((handle :i32) (reserved :u32) (mode :addr) (options :addr) (size-mode :u32) (size-opts :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((/= (wrap 32 reserved) 0) +vo-error-invalid-value+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutGetFlipStatusNative" :ret :i32 :args ((handle :i32) (status :addr))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= status 0) +vo-error-invalid-address+)
        (t (mem-write 64 status *dsp-flips* :le) (mem-write 64 (+ status 8) (floor *cpu-insns* 1600) :le)
           (mem-write 64 (+ status 16) *cpu-insns* :le) (mem-write 64 (+ status 24) *dsp-flip-arg* :le)
           (mem-write 64 (+ status 32) *cpu-insns* :le) (mem-write 64 (+ status 40) 0 :le)
           (mem-write 32 (+ status 48) 0 :le) (mem-write 32 (+ status 52) *dsp-q-count* :le)
           (mem-write 32 (+ status 56) *dsp-current* :le) (mem-write 32 (+ status 60) 0 :le)
           0)))
(defhle "libSceVideoOut" "sceVideoOutGetOutputStatusEx" :ret :i32 :args ((handle :i32) (status :addr))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= status 0) +vo-error-invalid-address+)
        (t (dotimes (i 6) (mem-write 64 (+ status (* 8 i)) 0 :le))
           (mem-write 32 status 1 :le) (mem-write 32 (+ status 4) 1 :le) (mem-write 64 (+ status 8) 3 :le)
           0)))
(defhle "libSceVideoOut" "sceVideoOutClearFlipMaster" :ret :i32 :args ((handle :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ 0))
(defhle "libSceVideoOut" "sceVideoOutAddDisplayPositionEvent" :ret :i32 :args ((eq :i64) (handle :i32) (udata :addr))
  (if (/= (wrap 32 handle) +vo-handle+)
      +vo-error-invalid-handle+
      (equeue-add eq +vo-disp-pos-ident+ +vo-filter+ #x21 udata)))
(defhle "libSceVideoOut" "sceVideoOutGetDeviceInfoEx_" :ret :i32 :args ((handle :i32) (reserved :addr) (info :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (dotimes (i (min (wrap 32 size) 128)) (mem-write 8 (+ info i) 0)) 0)))
(defhle "libSceVideoOut" "sceVideoOutCursorEnable" :ret :i32 :args ((a0 :i32) (a1 :i32) (a2 :addr))
  (cond ((/= (wrap 32 a0) +vo-handle+) +vo-error-invalid-handle+)
        ((/= (wrap 32 a1) 0) +vo-error-invalid-value+)
        (t (setq *vo-cursor-on* 1 *vo-cursor-addr* a2) 0)))
(defhle "libSceVideoOut" "sceVideoOutCursorSetImageAddress" :ret :i32 :args ((a0 :i32) (a1 :i32) (a2 :addr))
  (cond ((/= (wrap 32 a0) +vo-handle+) +vo-error-invalid-handle+)
        ((/= (wrap 32 a1) 0) +vo-error-invalid-value+)
        (t (setq *vo-cursor-addr* a2) 0)))
(defhle "libSceVideoOut" "sceVideoOutCursorIsUpdatePending" :ret :i32 :args ((handle :i32) (index :i32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((/= (wrap 32 index) 0) +vo-error-invalid-value+)
        (t 0)))
(defhle "libSceVideoOut" "sceVideoOutGetPortStatusInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (dotimes (i 8) (mem-write 64 (+ info (* 8 i)) 0 :le))
           (mem-write 32 info 1920 :le) (mem-write 32 (+ info 4) 1080 :le)
           (mem-write 32 (+ info 8) 3 :le)
           0)))
(defhle "libSceVideoOut" "sceVideoOutGetPortStatusInfo_" :ret :i32 :args ((handle :i32) (info :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (dotimes (i (min (wrap 32 size) 128)) (mem-write 8 (+ info i) 0))
           (when (>= (wrap 32 size) 12)
             (mem-write 32 info 1920 :le) (mem-write 32 (+ info 4) 1080 :le) (mem-write 32 (+ info 8) 3 :le))
           0)))
(defhle "libSceVideoOut" "sceVideoOutGetHdmiMonitorInfo_" :ret :i32 :args ((handle :i32) (info :addr) (size :u32))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (dotimes (i (min (wrap 32 size) 256)) (mem-write 8 (+ info i) 0)) 0)))
(defhle "libSceVideoOut" "sceVideoOutGetMonitorInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= info 0) +vo-error-invalid-address+)
        (t (dotimes (i 8) (mem-write 64 (+ info (* 8 i)) 0 :le)) 0)))
(defhle "libSceVideoOut" "sceVideoOutGetHandleByBus" :ret :i32 :args ((bus :i32))
  (if (= (wrap 32 bus) 0) +vo-handle+ +vo-error-invalid-handle+))
(defhle "libSceVideoOut" "sceVideoOutLockBuffer" :ret :i32 :args ((handle :i32) (index :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ 0))
(defhle "libSceVideoOut" "sceVideoOutUnlockBuffer" :ret :i32 :args ((handle :i32) (index :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ 0))
(defhle "libSceVideoOut" "sceVideoOutRemoveBuffer" :ret :i32 :args ((handle :i32) (index :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ 0))
(defhle "libSceVideoOut" "sceVideoOutRegisterBufferAttribute" :ret :i32 :args ((handle :i32) (attr :addr))
  (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
        ((= attr 0) +vo-error-invalid-address+)
        (t (let ((g *vo-groups*)) (setf (aref *vo-group-used* (min 3 g)) 1) (setq *vo-groups* (min 3 (+ g 1))) g))))
(defhle "libSceVideoOut" "sceVideoOutUnregisterBufferAttribute" :ret :i32 :args ((handle :i32) (attr-id :i32))
  (let ((g (wrap 32 attr-id)))
    (cond ((/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+)
          ((>= g 4) +vo-error-invalid-value+)
          (t (setf (aref *vo-group-used* g) 0) 0))))
(defhle "libSceVideoOut" "sceVideoOutSetBlankAfterResume" :ret :i32 :args ((handle :i32) (blank :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ (progn (setq *vo-blank-resume* (wrap 32 blank)) 0)))
(defhle "libSceVideoOut" "sceVideoOutSetDisplayEventPosition" :ret :i32 :args ((handle :i32) (pos :i32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ (progn (setq *vo-disp-pos* (wrap 32 pos)) 0)))
(defhle "libSceVideoOut" "sceVideoOutSetConfigurationMode" :ret :i32 :args ((handle :i32) (mode :u32))
  (if (/= (wrap 32 handle) +vo-handle+) +vo-error-invalid-handle+ (progn (setq *vo-config-mode* (wrap 32 mode)) 0)))
(defhle "libSceVideoOut" "sceVideoOutHdmiMonitorInfoIsSupportedVideoOutMode_" :ret :i32 :args ((info :addr) (mode :addr) (size :u32))
  (if (or (= info 0) (= mode 0)) 0 1))
(defhle "libSceVideoOut" "sceVideoOutHdmiMonitorInfoIsSupportedHdcpVersion" :ret :i32 :args ((info :addr) (ver :u32))
  (if (= info 0) 0 1))

;; the display's refresh (display.lisp's vblank every 1/60 s of the guest's clock, from the run loop
;; and the scheduler's timer): the vblank event, and the flip event of a flip done at it
(defun display-tick ()
  "a vblank when its time has come, and its events"
  (let ((r (display-vblank-due)))
    (unless (= r 0)
      (equeue-trigger +vo-vblank-ident+ +vo-filter+ 0))
    (when (= r 3)
      (equeue-trigger +vo-flip-ident+ +vo-filter+ (wrap 64 (ash *dsp-flip-arg* 16)))))
  nil)

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceVideoOut"
  "sceVideoOutGetBufferInformation" :ret :i32 :args ((handle :i32) (index :i32) (info :addr))
  "sceVideoOutAddBuffer" :ret :i32 :args ((handle :i32) (index :i32) (addr :addr) (attr-id :i32)))
