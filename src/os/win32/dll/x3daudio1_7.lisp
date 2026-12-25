;;;; x3daudio1_7.lisp - x3daudio1_7.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/x3daudio1_7/x3daudio1_7.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "x3daudio1_7.dll" :path "C:\\Windows\\System32\\x3daudio1_7.dll")

;;; ---- X3DAudio 3D positional audio math ([WINESRC] dlls/x3daudio1_7/, [MSDOCS-X3DAUDIO]) ----
;;; Shared with xaudio2_9.dll (which also exports X3DAudioInitialize and X3DAudioCalculate).

(defconstant +x3d-calc-matrix+ #x00000001)
(defconstant +x3d-calc-doppler+ #x00000020)
(defconstant +x3d-calc-lpf-direct+ #x00000004)
(defconstant +x3d-calc-lpf-reverb+ #x00000008)
(defconstant +x3d-calc-reverb+ #x00000010)
(defconstant +x3d-e-invalidarg+ #x80070057)

(defun x3d-sqrtf (x)
  "Zero-libm IEEE-754 single-float square root (bit seed + 3 Newton-Raphson steps)"
  (declare (type single-float x))
  (if (<= x 0.0)
      0.0
      (let* ((hx (* 0.5 x))
             (y (bits-f32 (- #x5F375A86 (ash (f32-bits x) -1)))))
        (declare (type single-float hx y))
        (setq y (* y (- 1.5 (* hx y y))))
        (setq y (* y (- 1.5 (* hx y y))))
        (setq y (* y (- 1.5 (* hx y y))))
        (* x y))))

(defun x3d-read-f32 (ea)
  (declare (type u64 ea))
  (bits-f32 (mem-read 32 ea :le)))

(defun x3d-write-f32 (ea v)
  (declare (type u64 ea) (type single-float v))
  (mem-write 32 ea (f32-bits v) :le)
  nil)

(defun x3d-clampf (v lo hi)
  (declare (type single-float v lo hi))
  (cond ((< v lo) lo) ((> v hi) hi) (t v)))

;; [WINESRC] dlls/x3daudio1_7/x3daudio.c, X3DAudioInitialize
(defun x3d-initialize (speaker-mask speed-bits instance)
  (declare (type u64 speaker-mask speed-bits instance))
  (let ((speed (bits-f32 (wrap 32 speed-bits))))
    (declare (type single-float speed))
    (cond ((or (= instance 0) (<= speed 0.0)) +x3d-e-invalidarg+)
          (t (let ((ch (max 1 (min 8 (popcnt 32 (wrap 32 speaker-mask))))))
               (declare (type u32 ch))
               (guest-zero instance 20)
               (mem-write 32 instance (wrap 32 speaker-mask) :le)
               (mem-write 32 (+ instance 4) (wrap 32 speed-bits) :le)
               (mem-write 32 (+ instance 8) ch :le)
               0)))))

;; [WINESRC] dlls/x3daudio1_7/x3daudio.c, X3DAudioCalculate
(defun x3d-calculate (instance listener emitter flags dsp)
  (declare (type u64 instance listener emitter flags dsp))
  (when (or (= instance 0) (= listener 0) (= emitter 0) (= dsp 0))
    (return-from x3d-calculate 0))
  (let* ((c-sound (let ((s (x3d-read-f32 (+ instance 4)))) (if (> s 0.0) s 343.5)))
         ;; Listener front (0..11), top (12..23), pos (24..35), vel (36..47)
         (fx (x3d-read-f32 listener)) (fy (x3d-read-f32 (+ listener 4))) (fz (x3d-read-f32 (+ listener 8)))
         (tx (x3d-read-f32 (+ listener 12))) (ty (x3d-read-f32 (+ listener 16))) (tz (x3d-read-f32 (+ listener 20)))
         (lx (x3d-read-f32 (+ listener 24))) (ly (x3d-read-f32 (+ listener 28))) (lz (x3d-read-f32 (+ listener 32)))
         (lvx (x3d-read-f32 (+ listener 36))) (lvy (x3d-read-f32 (+ listener 40))) (lvz (x3d-read-f32 (+ listener 44)))
         ;; Emitter pos (32..43), vel (44..55), CurveDistanceScaler (120), DopplerScaler (124)
         (ex (x3d-read-f32 (+ emitter 32))) (ey (x3d-read-f32 (+ emitter 36))) (ez (x3d-read-f32 (+ emitter 40)))
         (evx (x3d-read-f32 (+ emitter 44))) (evy (x3d-read-f32 (+ emitter 48))) (evz (x3d-read-f32 (+ emitter 52)))
         (dist-scale (let ((ds (x3d-read-f32 (+ emitter 120)))) (if (> ds 0.0) ds 1.0)))
         (dopp-scale (x3d-read-f32 (+ emitter 124)))
         ;; Relative vector d = emitter - listener
         (dx (- ex lx)) (dy (- ey ly)) (dz (- ez lz))
         (dist (x3d-sqrtf (+ (* dx dx) (* dy dy) (* dz dz))))
         ;; Right vector R = cross(Top, Front) in left-handed X3DAudio coordinates
         (rx (- (* ty fz) (* tz fy)))
         (ry (- (* tz fx) (* tx fz)))
         (rz (- (* tx fy) (* ty fx)))
         (rlen (x3d-sqrtf (+ (* rx rx) (* ry ry) (* rz rz))))
         (flen (x3d-sqrtf (+ (* fx fx) (* fy fy) (* fz fz))))
         (pan 0.0) (front 1.0)
         (atten (if (<= dist dist-scale) 1.0 (x3d-clampf (/ dist-scale dist) 0.0 1.0)))
         (v-list 0.0) (v-emit 0.0) (doppler 1.0))
    (declare (type single-float c-sound fx fy fz tx ty tz lx ly lz lvx lvy lvz ex ey ez evx evy evz
                   dist-scale dopp-scale dx dy dz dist rx ry rz rlen flen pan front atten v-list v-emit doppler))
    (when (> dist 0.0001)
      (let ((ux (/ dx dist)) (uy (/ dy dist)) (uz (/ dz dist)))
        (declare (type single-float ux uy uz))
        (when (> rlen 0.0001)
          (setq pan (x3d-clampf (/ (+ (* ux rx) (* uy ry) (* uz rz)) rlen) -1.0 1.0)))
        (when (> flen 0.0001)
          (setq front (x3d-clampf (/ (+ (* ux fx) (* uy fy) (* uz fz)) flen) -1.0 1.0)))
        (setq v-list (+ (* ux lvx) (* uy lvy) (* uz lvz))
              v-emit (+ (* ux evx) (* uy evy) (* uz evz)))))
    (when (/= (logand flags +x3d-calc-doppler+) 0)
      (let ((num (- c-sound (* v-list dopp-scale)))
            (den (- c-sound (* v-emit dopp-scale))))
        (declare (type single-float num den))
        (when (> den 0.01) (setq doppler (x3d-clampf (/ num den) 0.5 2.0)))))
    ;; Write matrix coefficients (SrcChannelCount x DstChannelCount, row-major by dst)
    (let ((mat (mem-read 64 dsp :le))
          (src-ch (mem-read 32 (+ dsp 16) :le))
          (dst-ch (mem-read 32 (+ dsp 20) :le)))
      (declare (type u64 mat) (type u32 src-ch dst-ch))
      (when (and (/= (logand flags +x3d-calc-matrix+) 0) (/= mat 0) (> src-ch 0) (> dst-ch 0))
        (let* ((gl (* atten (x3d-sqrtf (* 0.5 (- 1.0 pan)))))
               (gr (* atten (x3d-sqrtf (* 0.5 (+ 1.0 pan)))))
               (wf (x3d-sqrtf (* 0.5 (+ 1.0 front))))
               (wb (x3d-sqrtf (* 0.5 (- 1.0 front))))
               (norm (/ 1.0 (float src-ch 1.0))))
          (declare (type single-float gl gr wf wb norm))
          (dotimes (d (min dst-ch 8))
            (let ((g (cond ((= dst-ch 1) atten)
                           ((= dst-ch 2) (if (= d 0) gl gr))
                           ((= dst-ch 4) (cond ((= d 0) (* gl wf)) ((= d 1) (* gr wf))
                                               ((= d 2) (* gl wb)) (t (* gr wb))))
                           (t (cond ((= d 0) (* gl wf)) ((= d 1) (* gr wf))
                                    ((= d 2) (* atten wf 0.5)) ((= d 3) (* atten 0.25))
                                    ((= d 4) (* gl wb)) ((= d 5) (* gr wb))
                                    ((= d 6) (* gl 0.5)) (t (* gr 0.5)))))))
              (declare (type single-float g))
              (dotimes (s (min src-ch 8))
                (x3d-write-f32 (+ mat (* 4 (+ (* d src-ch) s))) (* g norm))))))))
    (when (/= (logand flags +x3d-calc-lpf-direct+) 0) (x3d-write-f32 (+ dsp 24) 1.0))
    (when (/= (logand flags +x3d-calc-lpf-reverb+) 0) (x3d-write-f32 (+ dsp 28) 1.0))
    (when (/= (logand flags +x3d-calc-reverb+) 0) (x3d-write-f32 (+ dsp 32) 0.0))
    (x3d-write-f32 (+ dsp 36) doppler)
    (x3d-write-f32 (+ dsp 40) 0.0)
    (x3d-write-f32 (+ dsp 44) dist)
    (x3d-write-f32 (+ dsp 48) v-emit)
    (x3d-write-f32 (+ dsp 52) v-list)
    0))

(defwin32-cdecl "X3DAudioInitialize" :ret :u32 :args ((speaker-mask :u32) (speed :f32) (instance :addr))
  (x3d-initialize speaker-mask speed instance))

(defwin32-cdecl "X3DAudioCalculate" :ret :void :args ((instance :addr) (listener :addr) (emitter :addr) (flags :u32) (dsp :addr))
  (x3d-calculate instance listener emitter flags dsp)
  nil)

;;; STUBS (tools/winspec): 0. A stub says its name at its first call and returns 0.
