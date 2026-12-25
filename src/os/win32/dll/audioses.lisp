;;;; audioses.lisp - audioses.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/audioses/audioses.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "audioses.dll" :path "C:\\Windows\\System32\\audioses.dll")

;;; ---- WASAPI Audio Session / IAudioClient / IAudioRenderClient / ISimpleAudioVolume ----
;;; [WINESRC] dlls/mmdevapi/client.c, include/audioclient.idl; [MSDOCS-WASAPI]

(defconstant +as-s-ok+ 0)
(defconstant +as-s-false+ 1)
(defconstant +as-e-nointerface+ #x80004002)
(defconstant +as-e-pointer+ #x80004003)
(defconstant +as-e-outofmemory+ #x8007000E)
(defconstant +as-e-invalidarg+ #x80070057)
(defconstant +as-e-not-initialized+ #x88890001)
(defconstant +as-e-already-init+ #x88890002)
(defconstant +as-e-unsupported-fmt+ #x88890008)
(defconstant +as-e-buf-too-large+ #x88890006)
(defconstant +as-max+ 16)

(declaim (type u64 *as-vt-client* *as-vt-render* *as-vt-vol*)
         (type (simple-array u8 (#.+as-max+)) *as-used* *as-init* *as-started* *as-muted*)
         (type (simple-array u32 (#.+as-max+)) *as-fmt* *as-ch* *as-rate* *as-bits* *as-align* *as-frames* *as-vol-bits*)
         (type (simple-array u64 (#.+as-max+)) *as-buf* *as-event* *as-render-obj* *as-vol-obj*))

(defparameter *as-vt-client* 0)
(defparameter *as-vt-render* 0)
(defparameter *as-vt-vol* 0)
(defparameter *as-used* (make-array +as-max+ :element-type 'u8 :initial-element 0))
(defparameter *as-init* (make-array +as-max+ :element-type 'u8 :initial-element 0))
(defparameter *as-started* (make-array +as-max+ :element-type 'u8 :initial-element 0))
(defparameter *as-muted* (make-array +as-max+ :element-type 'u8 :initial-element 0))
(defparameter *as-fmt* (make-array +as-max+ :element-type 'u32 :initial-element 3))
(defparameter *as-ch* (make-array +as-max+ :element-type 'u32 :initial-element 2))
(defparameter *as-rate* (make-array +as-max+ :element-type 'u32 :initial-element 48000))
(defparameter *as-bits* (make-array +as-max+ :element-type 'u32 :initial-element 32))
(defparameter *as-align* (make-array +as-max+ :element-type 'u32 :initial-element 8))
(defparameter *as-frames* (make-array +as-max+ :element-type 'u32 :initial-element 2048))
(defparameter *as-vol-bits* (make-array +as-max+ :element-type 'u32 :initial-element #x3F800000)) ; 1.0f
(defparameter *as-buf* (make-array +as-max+ :element-type 'u64 :initial-element 0))
(defparameter *as-event* (make-array +as-max+ :element-type 'u64 :initial-element 0))
(defparameter *as-render-obj* (make-array +as-max+ :element-type 'u64 :initial-element 0))
(defparameter *as-vol-obj* (make-array +as-max+ :element-type 'u64 :initial-element 0))

(defun as-guid-eq (p a b c d)
  (declare (type u64 p) (type u32 a b c d))
  (and (/= p 0)
       (= (mem-read 32 p :le) a) (= (mem-read 32 (+ p 4) :le) b)
       (= (mem-read 32 (+ p 8) :le) c) (= (mem-read 32 (+ p 12) :le) d)))

(defun as-ensure-vts ()
  (macrolet ((as-th (name) `(+ +thunk-base+ (* 16 (hle-resolve ,(import-key-of "audioses.dll" name))))))
    (when (= *as-vt-client* 0)
      (let ((v (d3-alloc 120)))
        (declare (type u64 v))
        (when (/= v 0)
          (d3-slot v 0 (as-th "$as$QueryInterface"))
          (d3-slot v 1 (as-th "$as$AddRef"))
          (d3-slot v 2 (as-th "$as$Release"))
          (d3-slot v 3 (as-th "$as$Client$Initialize"))
          (d3-slot v 4 (as-th "$as$Client$GetBufferSize"))
          (d3-slot v 5 (as-th "$as$Client$GetStreamLatency"))
          (d3-slot v 6 (as-th "$as$Client$GetCurrentPadding"))
          (d3-slot v 7 (as-th "$as$Client$IsFormatSupported"))
          (d3-slot v 8 (as-th "$as$Client$GetMixFormat"))
          (d3-slot v 9 (as-th "$as$Client$GetDevicePeriod"))
          (d3-slot v 10 (as-th "$as$Client$Start"))
          (d3-slot v 11 (as-th "$as$Client$Stop"))
          (d3-slot v 12 (as-th "$as$Client$Reset"))
          (d3-slot v 13 (as-th "$as$Client$SetEventHandle"))
          (d3-slot v 14 (as-th "$as$Client$GetService"))
          (setq *as-vt-client* v))))
    (when (= *as-vt-render* 0)
      (let ((v (d3-alloc 40)))
        (declare (type u64 v))
        (when (/= v 0)
          (d3-slot v 0 (as-th "$as$QueryInterface"))
          (d3-slot v 1 (as-th "$as$AddRef"))
          (d3-slot v 2 (as-th "$as$Release"))
          (d3-slot v 3 (as-th "$as$Render$GetBuffer"))
          (d3-slot v 4 (as-th "$as$Render$ReleaseBuffer"))
          (setq *as-vt-render* v))))
    (when (= *as-vt-vol* 0)
      (let ((v (d3-alloc 56)))
        (declare (type u64 v))
        (when (/= v 0)
          (d3-slot v 0 (as-th "$as$QueryInterface"))
          (d3-slot v 1 (as-th "$as$AddRef"))
          (d3-slot v 2 (as-th "$as$Release"))
          (d3-slot v 3 (as-th "$as$Vol$SetMasterVolume"))
          (d3-slot v 4 (as-th "$as$Vol$GetMasterVolume"))
          (d3-slot v 5 (as-th "$as$Vol$SetMute"))
          (d3-slot v 6 (as-th "$as$Vol$GetMute"))
          (setq *as-vt-vol* v)))))
  nil)

(defun as-new-obj (vt slot)
  (declare (type u64 vt) (type u32 slot))
  (let ((o (d3-alloc 32)))
    (declare (type u64 o))
    (when (/= o 0)
      (mem-write 64 o vt :le)
      (mem-write 64 (+ o 8) slot :le)
      (mem-write 64 (+ o 16) 1 :le))
    o))

(defun as-create-audio-client ()
  "Allocate an IAudioClient COM object (called by mmdevapi IMMDevice::Activate) -> addr or 0"
  (as-ensure-vts)
  (let ((slot +as-max+))
    (declare (type u32 slot))
    (dotimes (i +as-max+)
      (when (and (= slot +as-max+) (= (aref *as-used* i) 0)) (setq slot i)))
    (if (or (= slot +as-max+) (= *as-vt-client* 0))
        0
        (let ((o (as-new-obj *as-vt-client* slot)))
          (declare (type u64 o))
          (when (/= o 0)
            (setf (aref *as-used* slot) 1 (aref *as-init* slot) 0 (aref *as-started* slot) 0
                  (aref *as-muted* slot) 0 (aref *as-fmt* slot) 3 (aref *as-ch* slot) 2
                  (aref *as-rate* slot) 48000 (aref *as-bits* slot) 32 (aref *as-align* slot) 8
                  (aref *as-frames* slot) 2048 (aref *as-vol-bits* slot) #x3F800000
                  (aref *as-buf* slot) 0 (aref *as-event* slot) 0
                  (aref *as-render-obj* slot) 0 (aref *as-vol-obj* slot) 0))
          o))))

(defun as-write-mix-format (p)
  "Write default 48 kHz stereo f32 WAVEFORMATEXTENSIBLE (40 bytes) at P"
  (declare (type u64 p))
  (guest-zero p 40)
  (mem-write 16 p #xFFFE :le)            ; WAVE_FORMAT_EXTENSIBLE
  (mem-write 16 (+ p 2) 2 :le)           ; nChannels = 2
  (mem-write 32 (+ p 4) 48000 :le)       ; nSamplesPerSec
  (mem-write 32 (+ p 8) 384000 :le)      ; nAvgBytesPerSec
  (mem-write 16 (+ p 12) 8 :le)          ; nBlockAlign
  (mem-write 16 (+ p 14) 32 :le)         ; wBitsPerSample
  (mem-write 16 (+ p 16) 22 :le)         ; cbSize
  (mem-write 16 (+ p 18) 32 :le)         ; wValidBitsPerSample
  (mem-write 32 (+ p 20) 3 :le)          ; dwChannelMask = SPEAKER_FRONT_LEFT | RIGHT
  ;; KSDATAFORMAT_SUBTYPE_IEEE_FLOAT {00000003-0000-0010-8000-00AA00389B71}
  (mem-write 32 (+ p 24) 3 :le)
  (mem-write 32 (+ p 28) #x00100000 :le)
  (mem-write 32 (+ p 32) #xAA000080 :le)
  (mem-write 32 (+ p 36) #x719B3800 :le)
  nil)

(defun as-push-audio (slot frames)
  (declare (type u32 slot frames))
  (let* ((buf (aref *as-buf* slot))
         (fmt (aref *as-fmt* slot))
         (ch (aref *as-ch* slot))
         (bits (aref *as-bits* slot))
         (align (aref *as-align* slot))
         (gain (if (= (aref *as-muted* slot) 1) 0.0 (bits-f32 (aref *as-vol-bits* slot)))))
    (declare (type u64 buf) (type u32 fmt ch bits align) (type single-float gain))
    (when (or (= buf 0) (= align 0) (= ch 0)) (return-from as-push-audio nil))
    (dotimes (f frames)
      (let ((base (+ buf (* f align))) (sl 0.0) (sr 0.0))
        (declare (type u64 base) (type single-float sl sr))
        (cond ((and (= fmt 3) (= bits 32))
               (setq sl (bits-f32 (mem-read 32 base :le))
                     sr (if (>= ch 2) (bits-f32 (mem-read 32 (+ base 4) :le)) sl)))
              ((= bits 16)
               (setq sl (* (float (the s32 (sext 16 (mem-read 16 base :le))) 1.0) (/ 1.0 32768.0))
                     sr (if (>= ch 2) (* (float (the s32 (sext 16 (mem-read 16 (+ base 2) :le))) 1.0) (/ 1.0 32768.0)) sl)))
              ((= bits 32)
               (setq sl (* (float (the s32 (sext 32 (mem-read 32 base :le))) 1.0) (/ 1.0 2147483648.0))
                     sr (if (>= ch 2) (* (float (the s32 (sext 32 (mem-read 32 (+ base 4) :le))) 1.0) (/ 1.0 2147483648.0)) sl))))
        (audio-put (* sl gain) (* sr gain)))))
  nil)

;;; ---- COM methods ----

(defwin32-stdcall "$as$QueryInterface" :ret :u64 :args ((this :addr) (riid :addr) (out :addr))
  (cond ((= out 0) +as-e-pointer+)
        ((or (= this 0) (= riid 0)) (mem-write 64 out 0 :le) +as-e-invalidarg+)
        (t (let ((vt (mem-read 64 this :le)))
             (declare (type u64 vt))
             (cond ((or (as-guid-eq riid 0 0 #x000000C0 #x46000000)
                        (and (= vt *as-vt-client*)
                             (or (as-guid-eq riid #x1CB9AD4C #x4C32DBFA #xF5C278B1 #xB203A768)
                                 (as-guid-eq riid #x726778CD #x4EDA1083 #x13781F93 #x95C3A20A)))
                        (and (= vt *as-vt-render*)
                             (as-guid-eq riid #xF294ACFC #x44833146 #xDCADBFA7 #xE260C2A7))
                        (and (= vt *as-vt-vol*)
                             (as-guid-eq riid #x87CE5498 #x44E568D6 #xA46D1592 #xD883F87E)))
                    (mem-write 64 out this :le)
                    (mem-write 64 (+ this 16) (wrap 64 (+ (mem-read 64 (+ this 16) :le) 1)) :le)
                    +as-s-ok+)
                   (t (mem-write 64 out 0 :le) +as-e-nointerface+))))))

(defwin32-stdcall "$as$AddRef" :ret :u64 :args ((this :addr))
  (if (= this 0) 0
      (let ((n (wrap 64 (+ (mem-read 64 (+ this 16) :le) 1))))
        (mem-write 64 (+ this 16) n :le) n)))

(defwin32-stdcall "$as$Release" :ret :u64 :args ((this :addr))
  (if (= this 0) 0
      (let* ((c (mem-read 64 (+ this 16) :le)) (n (if (> c 0) (- c 1) 0)))
        (mem-write 64 (+ this 16) n :le) n)))

(defwin32-stdcall "$as$Client$Initialize" :ret :u64 :args ((this :addr) (mode :u32) (flags :u32) (dur :i64) (period :i64) (pfmt :addr) (session :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (declare (type u32 s))
    (cond ((or (= this 0) (= pfmt 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((= (aref *as-init* s) 1) +as-e-already-init+)
          (t (let* ((tag (mem-read 16 pfmt :le))
                    (ch (mem-read 16 (+ pfmt 2) :le))
                    (rate (mem-read 32 (+ pfmt 4) :le))
                    (align (mem-read 16 (+ pfmt 12) :le))
                    (bits (mem-read 16 (+ pfmt 14) :le))
                    (dur-s (sext 64 dur))
                    (nf (max 512 (min 16384 (if (> dur-s 0) (floor (* dur-s rate) 10000000) 2048)))))
               (declare (type u32 tag ch rate align bits) (type s64 dur-s nf))
               (when (= tag #xFFFE)
                 (setq tag (if (= (mem-read 32 (+ pfmt 24) :le) 3) 3 1)))
               (cond ((or (and (/= tag 1) (/= tag 3)) (= ch 0) (> ch 8) (< rate 8000) (> rate 192000))
                      +as-e-unsupported-fmt+)
                     (t (let* ((al (if (> align 0) align (* ch (ash bits -3))))
                               (bytes (* (wrap 64 nf) al))
                               (mem (if (<= bytes 4096) (d3-alloc bytes) (vm-alloc bytes))))
                          (declare (type u32 al) (type u64 bytes mem))
                          (if (= mem 0)
                              +as-e-outofmemory+
                              (progn
                                (setf (aref *as-init* s) 1 (aref *as-fmt* s) tag (aref *as-ch* s) ch
                                      (aref *as-rate* s) rate (aref *as-bits* s) bits (aref *as-align* s) al
                                      (aref *as-frames* s) (wrap 32 nf) (aref *as-buf* s) mem)
                                +as-s-ok+))))))))))

(defwin32-stdcall "$as$Client$GetBufferSize" :ret :u64 :args ((this :addr) (out :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (cond ((or (= this 0) (= out 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((= (aref *as-init* s) 0) +as-e-not-initialized+)
          (t (mem-write 32 out (aref *as-frames* s) :le) +as-s-ok+))))

(defwin32-stdcall "$as$Client$GetStreamLatency" :ret :u64 :args ((this :addr) (out :addr))
  (if (or (= this 0) (= out 0)) +as-e-invalidarg+ (progn (mem-write 64 out 100000 :le) +as-s-ok+)))

(defwin32-stdcall "$as$Client$GetCurrentPadding" :ret :u64 :args ((this :addr) (out :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (cond ((or (= this 0) (= out 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((= (aref *as-init* s) 0) +as-e-not-initialized+)
          (t (mem-write 32 out 0 :le) +as-s-ok+))))

(defwin32-stdcall "$as$Client$IsFormatSupported" :ret :u64 :args ((this :addr) (mode :u32) (pfmt :addr) (closest :addr))
  (when (/= closest 0) (mem-write 64 closest 0 :le))
  (if (or (= this 0) (= pfmt 0))
      +as-e-invalidarg+
      (let ((tag (mem-read 16 pfmt :le)) (ch (mem-read 16 (+ pfmt 2) :le)))
        (if (and (or (= tag 1) (= tag 3) (= tag #xFFFE)) (>= ch 1) (<= ch 8))
            +as-s-ok+
            +as-e-unsupported-fmt+))))

(defwin32-stdcall "$as$Client$GetMixFormat" :ret :u64 :args ((this :addr) (out :addr))
  (cond ((or (= this 0) (= out 0)) +as-e-pointer+)
        (t (let ((p (d3-alloc 48)))
             (declare (type u64 p))
             (if (= p 0) +as-e-outofmemory+ (progn (as-write-mix-format p) (mem-write 64 out p :le) +as-s-ok+))))))

(defwin32-stdcall "$as$Client$GetDevicePeriod" :ret :u64 :args ((this :addr) (defp :addr) (minp :addr))
  (when (/= defp 0) (mem-write 64 defp 100000 :le))
  (when (/= minp 0) (mem-write 64 minp 30000 :le))
  +as-s-ok+)

(defwin32-stdcall "$as$Client$Start" :ret :u64 :args ((this :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (cond ((or (= this 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((= (aref *as-init* s) 0) +as-e-not-initialized+)
          (t (setf (aref *as-started* s) 1) +as-s-ok+))))

(defwin32-stdcall "$as$Client$Stop" :ret :u64 :args ((this :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (when (< s +as-max+) (setf (aref *as-started* s) 0))
    +as-s-ok+))

(defwin32-stdcall "$as$Client$Reset" :ret :u64 :args ((this :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (when (< s +as-max+) (setf (aref *as-started* s) 0))
    +as-s-ok+))

(defwin32-stdcall "$as$Client$SetEventHandle" :ret :u64 :args ((this :addr) (ev :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (when (< s +as-max+) (setf (aref *as-event* s) ev))
    +as-s-ok+))

(defwin32-stdcall "$as$Client$GetService" :ret :u64 :args ((this :addr) (riid :addr) (ppv :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (declare (type u32 s))
    (cond ((or (= this 0) (= ppv 0)) +as-e-pointer+)
          ((or (= riid 0) (>= s +as-max+)) (mem-write 64 ppv 0 :le) +as-e-invalidarg+)
          ((= (aref *as-init* s) 0) (mem-write 64 ppv 0 :le) +as-e-not-initialized+)
          ;; IID_IAudioRenderClient {F294ACFC-3146-4483-A7BF-ADDCA7C260E2}
          ((as-guid-eq riid #xF294ACFC #x44833146 #xDCADBFA7 #xE260C2A7)
           (when (= (aref *as-render-obj* s) 0)
             (setf (aref *as-render-obj* s) (as-new-obj *as-vt-render* s)))
           (mem-write 64 ppv (aref *as-render-obj* s) :le)
           (if (= (aref *as-render-obj* s) 0) +as-e-outofmemory+ +as-s-ok+))
          ;; IID_ISimpleAudioVolume {87CE5498-68D6-44E5-9215-6DA47EF883D8}
          ((as-guid-eq riid #x87CE5498 #x44E568D6 #xA46D1592 #xD883F87E)
           (when (= (aref *as-vol-obj* s) 0)
             (setf (aref *as-vol-obj* s) (as-new-obj *as-vt-vol* s)))
           (mem-write 64 ppv (aref *as-vol-obj* s) :le)
           (if (= (aref *as-vol-obj* s) 0) +as-e-outofmemory+ +as-s-ok+))
          (t (mem-write 64 ppv 0 :le) +as-e-nointerface+))))

(defwin32-stdcall "$as$Render$GetBuffer" :ret :u64 :args ((this :addr) (nframes :u32) (ppdata :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))) (nf (wrap 32 nframes)))
    (declare (type u32 s nf))
    (cond ((or (= this 0) (= ppdata 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((> nf (aref *as-frames* s)) +as-e-buf-too-large+)
          (t (mem-write 64 ppdata (aref *as-buf* s) :le) +as-s-ok+))))

(defwin32-stdcall "$as$Render$ReleaseBuffer" :ret :u64 :args ((this :addr) (nframes :u32) (flags :u32))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))) (nf (wrap 32 nframes)))
    (declare (type u32 s nf))
    (cond ((or (= this 0) (>= s +as-max+)) +as-e-invalidarg+)
          ((> nf (aref *as-frames* s)) +as-e-invalidarg+)
          (t (when (and (> nf 0) (= (logand flags 2) 0))
               (as-push-audio s nf))
             +as-s-ok+))))

(defwin32-stdcall "$as$Vol$SetMasterVolume" :ret :u64 :args ((this :addr) (level :f32) (ctx :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))) (v (bits-f32 (wrap 32 level))))
    (declare (type u32 s) (type single-float v))
    (cond ((or (= this 0) (>= s +as-max+) (< v 0.0) (> v 1.0)) +as-e-invalidarg+)
          (t (setf (aref *as-vol-bits* s) (wrap 32 level)) +as-s-ok+))))

(defwin32-stdcall "$as$Vol$GetMasterVolume" :ret :u64 :args ((this :addr) (out :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (cond ((or (= this 0) (= out 0) (>= s +as-max+)) +as-e-invalidarg+)
          (t (mem-write 32 out (aref *as-vol-bits* s) :le) +as-s-ok+))))

(defwin32-stdcall "$as$Vol$SetMute" :ret :u64 :args ((this :addr) (mute :i32) (ctx :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (when (< s +as-max+) (setf (aref *as-muted* s) (if (= mute 0) 0 1)))
    +as-s-ok+))

(defwin32-stdcall "$as$Vol$GetMute" :ret :u64 :args ((this :addr) (out :addr))
  (let ((s (wrap 32 (mem-read 64 (+ this 8) :le))))
    (cond ((or (= this 0) (= out 0) (>= s +as-max+)) +as-e-invalidarg+)
          (t (mem-write 32 out (aref *as-muted* s) :le) +as-s-ok+))))

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
