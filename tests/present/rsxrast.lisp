;;;; rsxrast.lisp - GPU-free end-to-end test of XSPE_GPU=rsx (src/present/rsxraster.lisp) vs CPU swraster.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Runs three 8x8 scenes (depth test, alpha blend + scissor, textured + bank-1 constant modulation with
;;;; FP cache hit, plus a refused alpha-test draw falling back to CPU tiles) through PRESENT-SW-CLEAR /
;;;; PRESENT-SW-DRAW -> RSXRASTER (grvrsx VP+FP compilation, compile-time planned RSX-HD-EMIT-* FIFO,
;;;; reference RSX execution) and checks every single pixel bit-for-bit against exact expected values.

(in-package :present)

(defconstant +argb+ (texfmt-code isa.rsx::rsx-surf-a8r8g8b8))
(defconstant +z24s8+ (texfmt-code isa.rsx::rsx-surf-z24s8))
(defconstant +tex-argb+ (texfmt-code isa.rsx::rsx-tex-a8r8g8b8))
(defconstant +colour-at+ #x10000)
(defconstant +depth-at+ #x20000)
(defconstant +texture-at+ #x30000)

(defvar *g* (make-gfx))
(defparameter *bad* 0)
(defparameter *quad* nil)
(defparameter *fp-mode* 0 "0: pass-through varying 0, 1: sample tex0 * bank1[0..3]")
(defvar *mod-consts* (make-array 4 :element-type 'u32 :initial-element #x3F800000))

;;; ---- Machine pair hooks (PRESENT-SW-* + PRESENT-GRV-FP-*) -----------------------------------------

(defun present-sw-program-begin (gfx)
  (declare (ignore gfx))
  (setq *sw-varying-mask* 1 *sw-fs-kills* 0 *sw-fs-writes-depth* 0)
  (setf (aref *sw-varying-interp* 0) (gfx-code shade-interp smooth))
  1)

(defun present-sw-vertex (gfx w v)
  (declare (ignore gfx))
  (destructuring-bind (x0 x1 z . colour) *quad*
    (let ((right (aref #(0 1 0 0 1 1) v)) (low (aref #(0 0 1 1 0 1) v)))
      (loop for c from 0 for p in (list (- (/ (if (= right 1) x1 x0) 4.0) 1.0) (- (* 2.0 low) 1.0) z 1.0)
            do (setf (sw-vs-out w 0 c) p))
      (loop for c from 0 for p in (if (= *fp-mode* 1) (list (float right 1.0) (float low 1.0) 0.0 1.0) colour)
            do (setf (sw-vs-out w 1 c) p))))
  nil)

(defun present-sw-fragment (w)
  (if (= *fp-mode* 1)
      (let ((texel (present-sw-sample 0 (sw-fs-in w 0 0) (sw-fs-in w 0 1) (gfx-code shade-lod explicit) 0
                                      (vec4-bits 0 0 0 0) (vec4-bits 0 0 0 0))))
        (dotimes (c 4)
          (setf (sw-fs-out w 0 c) (* (bits-f32 (vec4-ref texel c)) (bits-f32 (aref *mod-consts* c))))))
      (dotimes (c 4) (setf (sw-fs-out w 0 c) (sw-fs-in w 0 c))))
  1)

(defun present-grv-fp-hash ()
  (if (= *fp-mode* 1) #x2222222200000002 #x1111111100000001))

(defun present-grv-fp-input (input back)
  (declare (ignore back))
  (if (= input 0) 0 255))

(defun present-grv-fp-writes-depth () 0)

(defun present-grv-fp-constants (banks)
  (dotimes (c 4)
    (setf (aref banks (+ 2048 c)) (aref *mod-consts* c)))
  nil)

(defun present-grv-fp-graph ()
  (grv-reset)
  (let ((st (grv "state0" :imm 0)))
    (if (= *fp-mode* 0)
        ;; Pass guest input 0 (remapped to RSX TEX0 by rsxraster) straight to colour output 0
        (dotimes (c 4)
          (setq st (grv "output" st (grv "input" :imm c) :imm c)))
        ;; Sample unit 0 at input 0 (u, v) and multiply by bank-1 constant [0..3]
        (let ((c0 (grv "const" :imm 0)))
          (grv-stage 0 (grv "input" :imm 0))
          (grv-stage 1 (grv "input" :imm 1))
          (grv-stage 2 c0)
          (grv-stage 3 c0)
          (let ((smp (grv-sample 0 (gfx-code shade-dim dim-2d) (gfx-code shade-lod implicit) 0 4)))
            (dotimes (c 4)
              (let* ((ch (grv-out smp c +grv-u32+))
                     (k (grv "cbank" (grv "const" :imm c) :imm 1))
                     (m (grv "fmul" ch k)))
                (setq st (grv "output" st m :imm c)))))))
    (grv-root st))
  1)

;;; ---- Scene helpers --------------------------------------------------------------------------------

(defun begin-picture (r g b)
  (let ((gfx *g*))
    (setf (gs pass x) 0 (gs pass y) 0 (gs pass width) 8 (gs pass height) 8 (gs color-target count) 1
          (gs color-target 0 format) +argb+ (gs attachment 0 address) +colour-at+ (gs attachment 0 pitch) 32
          (gs depth-target format) +z24s8+ (gs depth-attachment address) +depth-at+ (gs depth-attachment pitch) 32
          (gs blend 0 write-enable) 1 (gs blend 0 write-mask) 15 (gs blend 0 enable) 0
          (gs depth test) 0 (gs depth write) 0 (gs stencil test) 0 (gs alpha-test enable) 0
          (gs logic-op enable) 0 (gs texture 0 enable) 0
          (gs viewport 0 x) 0.0 (gs viewport 0 y) 0.0 (gs viewport 0 width) 8.0 (gs viewport 0 height) 8.0
          (gs viewport 0 min-depth) 0.0 (gs viewport 0 max-depth) 1.0
          (gs scissor count) 1 (gs scissor 0 x) 0 (gs scissor 0 y) 0 (gs scissor 0 width) 8 (gs scissor 0 height) 8
          (gs primitive topology) (gfx-code topology triangle-list) (gs draw kind) (gfx-code draw-kind direct)
          (gs draw first) 0 (gs draw count) 6 (gs draw instances) 1)
    (gfx-clear gfx 3 0 r g b 1.0 1.0 0 0 0 8 8)
    (present-sw-clear gfx)))

(defun draw-quad (&rest quad)
  (let ((*quad* quad))
    (unless (= (present-sw-draw *g*) 1)
      (incf *bad*)
      (format t "WRONG a draw was skipped~%"))))

(defun set-blend (src dst)
  (let ((gfx *g*))
    (setf (gs blend 0 enable) 1 (gs blend 0 src-color) src (gs blend 0 dst-color) dst
          (gs blend 0 src-alpha) src (gs blend 0 dst-alpha) dst
          (gs blend 0 color-op) (gfx-code blend-op add) (gs blend 0 alpha-op) (gfx-code blend-op add))))

(defun check-picture (what expected)
  (let ((wrong 0))
    (dotimes (y 8)
      (dotimes (x 8)
        (unless (= (present-sw-surface-pixel +colour-at+ x y) (nth (+ (* 2 (floor y 4)) (floor x 4)) expected))
          (incf wrong))))
    (incf *bad* wrong)
    (format t "~:[WRONG~;ok   ~] ~A:~{ ~8,'0X~}~%" (= wrong 0) what
            (loop for (x y) in '((0 0) (7 0) (0 7) (7 7)) collect (present-sw-surface-pixel +colour-at+ x y)))))

(defun rsxrast-run ()
  (let ((gfx *g*))
    ;; 1. Depth test: near green on left half, far red everywhere, mid blue everywhere (all on RSX)
    (setq *fp-mode* 0)
    (begin-picture 0.0 0.0 0.0)
    (setf (gs depth test) 1 (gs depth write) 1 (gs depth compare) (gfx-code compare-op less))
    (draw-quad 0 4 0.25 0.0 1.0 0.0 1.0)
    (draw-quad 0 8 0.75 1.0 0.0 0.0 1.0)
    (draw-quad 0 8 0.50 0.0 0.0 1.0 1.0)
    (check-picture "depth test (green near, blue mid, red far)" '(#xFF00FF00 #xFFFF0000 #xFF00FF00 #xFFFF0000))

    ;; 2. Alpha blend + scissor: blue clear, red left half, 20% white blended over [0..8, 0..4] top half
    (begin-picture 0.0 0.0 1.0)
    (draw-quad 0 4 0.5 1.0 0.0 0.0 1.0)
    (setf (gs scissor 0 x) 0 (gs scissor 0 y) 0 (gs scissor 0 width) 8 (gs scissor 0 height) 4)
    (set-blend (gfx-code blend-factor src-alpha) (gfx-code blend-factor one-minus-src-alpha))
    (draw-quad 0 8 0.5 1.0 1.0 1.0 0.2)
    (check-picture "blend + top-half scissor" '(#xD63333FF #xD6FF3333 #xFF0000FF #xFFFF0000))

    ;; 3. Textured quad + bank-1 constant modulation + FP cache hit with new constants
    ;;    2x2 A8R8G8B8 texture: TL=red, TR=green, BL=blue, BR=white
    (mem-write 32 (+ +texture-at+ 0)  #xFFFF0000)
    (mem-write 32 (+ +texture-at+ 4)  #xFF00FF00)
    (mem-write 32 (+ +texture-at+ 8)  #xFF0000FF)
    (mem-write 32 (+ +texture-at+ 12) #xFFFFFFFF)
    (setq *fp-mode* 1)
    (begin-picture 0.0 0.0 0.0)
    (setf (gs texture 0 enable) 1 (gs texture 0 kind) (gfx-code texture-kind d2)
          (gs texture 0 format) +tex-argb+ (gs texture 0 address) +texture-at+
          (gs texture 0 layout) (gfx-code texture-layout linear) (gs texture 0 pitch) 8
          (gs texture 0 width) 2 (gs texture 0 height) 2 (gs texture 0 levels) 1
          (gs texture 0 swizzle-r) (gfx-code component-swizzle r)
          (gs texture 0 swizzle-g) (gfx-code component-swizzle g)
          (gs texture 0 swizzle-b) (gfx-code component-swizzle b)
          (gs texture 0 swizzle-a) (gfx-code component-swizzle a)
          (gs sampler 0 min-filter) (gfx-code filter nearest) (gs sampler 0 mag-filter) (gfx-code filter nearest)
          (gs sampler 0 address-u) (gfx-code address-mode clamp-to-edge)
          (gs sampler 0 address-v) (gfx-code address-mode clamp-to-edge))
    ;; First draw: modulate by (1.0, 1.0, 1.0, 1.0)
    (dotimes (c 4) (setf (aref *mod-consts* c) (f32-bits 1.0)))
    (draw-quad 0 8 0.5 0.0 0.0 0.0 1.0)
    (check-picture "textured quad (mod 1.0)" '(#xFF0000FF #xFF00FF00 #xFFFF0000 #xFFFFFFFF))
    ;; Second draw: same FP hash (cache hit!), patched bank-1 constant = (0.5, 0.5, 0.5, 1.0)
    (setf (aref *mod-consts* 0) (f32-bits 0.5) (aref *mod-consts* 1) (f32-bits 0.5)
          (aref *mod-consts* 2) (f32-bits 0.5) (aref *mod-consts* 3) (f32-bits 1.0))
    (draw-quad 0 8 0.5 0.0 0.0 0.0 1.0)
    (check-picture "textured quad (cached FP, mod 0.5)" '(#xFF000080 #xFF008000 #xFF800000 #xFF808080))

    ;; 4. Refusal + clean CPU fallback: enable alpha-test -> RSX refuses, syncs surface, CPU draws right half
    (setq *fp-mode* 0)
    (setf (gs texture 0 enable) 0 (gs alpha-test enable) 1 (gs alpha-test compare) (gfx-code compare-op greater)
          (gs alpha-test reference) 0.5)
    (draw-quad 4 8 0.5 1.0 1.0 0.0 1.0)
    (check-picture "refused alpha-test fallback preserves left half" '(#xFF000080 #xFF00FFFF #xFF800000 #xFF00FFFF))

    (present-sw-gpu-summary)
    (when (or (/= *bad* 0) (/= *rsxr-draws* 7) (/= *rsxr-clears* 3)
              (/= *rsxr-fp-compiled* 2) (= *rsxr-fp-hits* 0)
              (/= (aref *rsxr-refuse-n* +rsxr-r-state+) 1))
      (format t "FAILED bad=~D draws=~D clears=~D fp=~D fp-hits=~D ref-state=~D~%"
              *bad* *rsxr-draws* *rsxr-clears* *rsxr-fp-compiled* *rsxr-fp-hits*
              (aref *rsxr-refuse-n* +rsxr-r-state+))
      (error "present_rsxrast failed"))
    (format t "present_rsxrast: all checks passed~%")))

(rsxrast-run)
