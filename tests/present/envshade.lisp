;;;; envshade.lisp - host-neutral core:grv fixed-function envshade tests via grvrun (no GPU needed).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Builds core:env-shade-vs-graph and core:env-shade-fp-graph (src/core/gfx/envshade.lisp),
;;;; executes them on the CPU grv interpreter (src/isel/grvrun.lisp), and verifies:
;;;;   1. vertex shader clip y/z negation and attributes 1..6 passthrough
;;;;   2. combiner ops (replace, modulate, add, add-signed, interpolate, subtract, dot3-rgb,
;;;;      dot3-rgba, mult-add, add-mult), operands (0..9), scales (1x/2x/4x), 6-stage buffer chaining
;;;;   3. textures 0..2: 2D (s, 1-t), projected (s/w, 1-t/w), cube (s, t, w), and 2D shadow compare
;;;;   4. fragment lighting: directional/positional, two-sided, bump map (renorm on/off & tangent),
;;;;      shadow mask (normal & inverted), LUTs (D0/D1/RR/RG/RB/Fresnel/spot/dist), geometric factor
;;;;   5. procedural texture (noise, shifts, clamps, combiners, nearest & linear filter, separate alpha)
;;;;   6. depth-LUT fog (normal and depth-flipped)
;;;;   7. alpha test across all 8 compare ops (kill mask bit-exact)
;;;;   8. env-shade-key sensitivity

(in-package :isel)

(defvar *g* (make-gfx))
(defvar *frame* (make-array +gf-size+ :element-type 'u32 :initial-element 0))
(defvar *banks* (make-array 4096 :element-type 'u32 :initial-element 0))
(defvar *data* (make-array 8192 :element-type 'u32 :initial-element 0))
(defparameter *es-checks* 0)
(defparameter *es-tex* (make-array 12 :element-type 'single-float :initial-element 1.0))
(defparameter *es-smp-dim* 0)
(defparameter *es-smp-lod* 0)
(defparameter *es-smp-s* 0.0)
(defparameter *es-smp-t* 0.0)
(defparameter *es-smp-r* 0.0)

(defun es-assert (ok msg)
  (unless ok (error "present_envshade FAIL: ~A" msg))
  (setq *es-checks* (+ *es-checks* 1)))

(defun es-near (got want eps label)
  (es-assert (< (abs (- got want)) eps)
             (format nil "~A: got ~,5F want ~,5F" label got want)))

(defun grvrun-load (binding addr)
  (declare (type u32 binding addr))
  (if (= binding 1)
      (let ((w (ash addr -2)))
        (if (< w 8192) (aref *data* w) 0))
      0))

(defun grvrun-sample (frame imm n mask)
  (declare (type (simple-array u32 (8192)) frame) (type u32 imm n mask) (ignore n))
  (let ((unit (logand imm #xFF))
        (dim (logand (ash imm -8) 15))
        (lod (logand (ash imm -12) 15)))
    (setq *es-smp-dim* dim
          *es-smp-lod* lod
          *es-smp-s* (bits-f32 (aref frame (+ +gf-sarg+ 0)))
          *es-smp-t* (bits-f32 (aref frame (+ +gf-sarg+ 8)))
          *es-smp-r* (bits-f32 (aref frame (+ +gf-sarg+ 16))))
    (dotimes (l 8)
      (when (logbitp l mask)
        (dotimes (c 4)
          (let ((v (if (< unit 3) (aref *es-tex* (+ (* 4 unit) c)) 0.0)))
            (setf (aref frame (+ +gf-sres+ (* 8 c) l)) (f32-bits v)))))))
  nil)

(defun set-tex (u r g b a)
  (setf (aref *es-tex* (+ (* 4 u) 0)) r
        (aref *es-tex* (+ (* 4 u) 1)) g
        (aref *es-tex* (+ (* 4 u) 2)) b
        (aref *es-tex* (+ (* 4 u) 3)) a))

(defun set-in (slot x y z w)
  (let ((vals (list x y z w)))
    (dotimes (c 4)
      (setf (aref *frame* (+ +gf-in+ (* 8 (+ (* 4 slot) c)) 0)) (f32-bits (nth c vals))))))

(defun reset-state ()
  (setq *g* (make-gfx))
  (dotimes (i 8192) (setf (aref *data* i) 0))
  (dotimes (u 3) (set-tex u 1.0 1.0 1.0 1.0))
  (setf (gfx-ref *g* env-stage count) 1))

(defun run-fp (&key (col '(1.0 1.0 1.0 1.0)) (tc01 '(0.25 0.75 0.5 0.25)) (tc2 '(0.1 0.2 0.0 0.0))
                    (quat '(0.0 0.0 0.0 1.0)) (view '(0.0 0.0 1.0 0.0)) (tcw '(1.0 0.0 0.0 0.0))
                    (frag '(0.5 0.5 0.5 1.0)))
  (es-assert (= (env-shade-fp-graph *g*) 1) "env-shade-fp-graph builds")
  (grvrun-prepare)
  (dotimes (i +gf-size+) (setf (aref *frame* i) 0))
  (setf (aref *frame* +gf-ctl+) 1
        (aref *frame* (+ +gf-ctl+ 1)) 1)
  (setq *grvrun-undefined* 0)
  (apply #'set-in 0 col)
  (apply #'set-in 1 tc01)
  (apply #'set-in 2 tc2)
  (apply #'set-in 3 quat)
  (apply #'set-in 4 view)
  (apply #'set-in 5 tcw)
  (apply #'set-in 6 frag)
  (es-assert (= (grvrun-wave *frame* *banks* 0 0 0 0) 0) "grvrun-wave executes env-shade-fp-graph")
  (es-assert (= *grvrun-undefined* 0) "no undefined values in env-shade-fp-graph")
  (values (bits-f32 (aref *frame* (+ +gf-out+ 0)))
          (bits-f32 (aref *frame* (+ +gf-out+ 8)))
          (bits-f32 (aref *frame* (+ +gf-out+ 16)))
          (bits-f32 (aref *frame* (+ +gf-out+ 24)))
          (logand (aref *frame* (+ +gf-ctl+ 2)) 1)))

(defun pack-rgba (r g b a)
  (logior (logand r 255) (ash (logand g 255) 8) (ash (logand b 255) 16) (ash (logand a 255) 24)))

;;; 1. Vertex shader clip y/z negation and attribute passthrough
(defun test-vs ()
  (es-assert (= (env-shade-vs-graph) 1) "env-shade-vs-graph builds")
  (grv-dead)
  (dotimes (i +gf-size+) (setf (aref *frame* i) 0))
  (setf (aref *frame* +gf-ctl+) 1
        (aref *frame* (+ +gf-ctl+ 1)) 1)
  (set-in 0 0.25 0.5 -0.75 1.0)
  (loop for s from 1 to 6 do
    (set-in s (+ 0.1 s) (+ 0.2 s) (+ 0.3 s) (+ 0.4 s)))
  (es-assert (= (grvrun *frame* *banks*) 0) "grvrun executes env-shade-vs-graph")
  (es-near (bits-f32 (aref *frame* (+ +gf-out+ 0))) 0.25 1e-6 "vs pos.x")
  (es-near (bits-f32 (aref *frame* (+ +gf-out+ 8))) -0.5 1e-6 "vs pos.y negated")
  (es-near (bits-f32 (aref *frame* (+ +gf-out+ 16))) 0.75 1e-6 "vs pos.z negated")
  (es-near (bits-f32 (aref *frame* (+ +gf-out+ 24))) 1.0 1e-6 "vs pos.w")
  (loop for s from 1 to 6 do
    (dotimes (c 4)
      (let ((in-b (aref *frame* (+ +gf-in+ (* 8 (+ (* 4 s) c)) 0)))
            (out-b (aref *frame* (+ +gf-out+ (* 8 (+ (* 4 s) c)) 0))))
        (es-assert (= in-b out-b) (format nil "vs slot ~D comp ~D" s c))))))

;;; 2. Combiner ops, operands, scales, and buffer chaining
(defun test-combiner ()
  ;; replace constant + interpolate + buffer chaining + scale 2x
  (reset-state)
  (setf (gfx-ref *g* env-stage count) 3)
  (setf (aref *data* 0) (pack-rgba 51 102 153 204))
  (setf (aref *data* 1) (pack-rgba 255 0 0 128))
  (setf (aref *data* 6) (pack-rgba 20 40 60 80)) ; initial buffer
  ;; stage 0: constant (source 8), save to buffer
  (setf (gfx-ref *g* env-stage 0 color-source0) 8 (gfx-ref *g* env-stage 0 alpha-source0) 8
        (gfx-ref *g* env-stage 0 color-op) 0 (gfx-ref *g* env-stage 0 alpha-op) 0
        (gfx-ref *g* env-stage 0 buffer-color) 1 (gfx-ref *g* env-stage 0 buffer-alpha) 1)
  ;; stage 1: dot3-rgb of (1, 0.5, 0.5) and (1, 0.5, 0.5) -> 4*(0.5*0.5) = 1.0
  (setf (gfx-ref *g* env-stage 1 color-source0) 0 (gfx-ref *g* env-stage 1 color-source1) 0
        (gfx-ref *g* env-stage 1 color-op) 6 (gfx-ref *g* env-stage 1 alpha-source0) 7 ; buffer (initial)
        (gfx-ref *g* env-stage 1 alpha-op) 0)
  ;; stage 2: modulate previous (1.0) with buffer (saved stage 0 = 51/255, 102/255, 153/255), scale 2x
  (setf (gfx-ref *g* env-stage 2 color-source0) 9 (gfx-ref *g* env-stage 2 color-source1) 7
        (gfx-ref *g* env-stage 2 color-op) 1 (gfx-ref *g* env-stage 2 color-scale) 2
        (gfx-ref *g* env-stage 2 alpha-source0) 7 (gfx-ref *g* env-stage 2 alpha-op) 0)
  (multiple-value-bind (r g b a kill) (run-fp :col '(1.0 0.5 0.5 1.0))
    (es-near r (/ 102.0 255.0) 1e-3 "comb r")
    (es-near g (/ 204.0 255.0) 1e-3 "comb g")
    (es-near b 1.0 1e-3 "comb b clamped")
    (es-near a (/ 204.0 255.0) 1e-3 "comb a from saved buffer")
    (es-assert (= kill 0) "comb no kill"))
  ;; test add, add-signed, interpolate, subtract, mult-add, add-mult
  (dolist (spec '((2 0.3 0.4 0.0 0.7)    ; add
                  (3 0.4 0.5 0.0 0.4)    ; add-signed: 0.4+0.5-0.5=0.4
                  (4 0.8 0.2 0.25 0.35)  ; interp: 0.8*0.25 + 0.2*0.75 = 0.35
                  (5 0.7 0.2 0.0 0.5)    ; sub
                  (8 0.5 0.4 0.3 0.5)    ; mult-add: 0.5*0.4+0.3=0.5
                  (9 0.3 0.4 0.5 0.35))) ; add-mult: (0.3+0.4)*0.5=0.35
    (destructuring-bind (op va vb vc want) spec
      (reset-state)
      (setf (aref *data* 0) (pack-rgba (round (* vb 255)) 0 0 255))
      (set-tex 0 vc vc vc vc)
      (setf (gfx-ref *g* texture 0 enable) 1
            (gfx-ref *g* env-stage 0 color-source0) 0
            (gfx-ref *g* env-stage 0 color-source1) 8
            (gfx-ref *g* env-stage 0 color-source2) 3
            (gfx-ref *g* env-stage 0 color-op) op
            (gfx-ref *g* env-stage 0 alpha-source0) 0
            (gfx-ref *g* env-stage 0 alpha-op) 0)
      (multiple-value-bind (r g b a kill) (run-fp :col (list va 0.0 0.0 1.0))
        (declare (ignore g b a kill))
        (es-near r want 0.01 (format nil "comb-op-~D" op)))))
  ;; initial buffer (word 6) read by stage 1 when stage 0 does not overwrite buffer
  (reset-state)
  (setf (gfx-ref *g* env-stage count) 2
        (aref *data* 6) (pack-rgba 40 80 120 160)
        (gfx-ref *g* env-stage 0 color-source0) 0 (gfx-ref *g* env-stage 0 alpha-source0) 0
        (gfx-ref *g* env-stage 1 color-source0) 7 (gfx-ref *g* env-stage 1 alpha-source0) 7)
  (multiple-value-bind (r g b a kill) (run-fp :col '(1.0 1.0 1.0 1.0))
    (declare (ignore kill))
    (es-near r (/ 40.0 255.0) 1e-3 "init-buf r")
    (es-near g (/ 80.0 255.0) 1e-3 "init-buf g")
    (es-near b (/ 120.0 255.0) 1e-3 "init-buf b")
    (es-near a (/ 160.0 255.0) 1e-3 "init-buf a"))
  ;; all 10 color operands and all 10 alpha operands on (0.2, 0.4, 0.6, 0.8)
  (dolist (spec '((0 0.2 0.4 0.6 0.8)
                  (1 0.8 0.6 0.4 0.2)
                  (2 0.8 0.8 0.8 0.8)
                  (3 0.2 0.2 0.2 0.2)
                  (4 0.2 0.2 0.2 0.2)
                  (5 0.8 0.8 0.8 0.8)
                  (6 0.4 0.4 0.4 0.4)
                  (7 0.6 0.6 0.6 0.6)
                  (8 0.6 0.6 0.6 0.6)
                  (9 0.4 0.4 0.4 0.4)))
    (destructuring-bind (op wr wg wb wa) spec
      (reset-state)
      (setf (gfx-ref *g* env-stage 0 color-source0) 0 (gfx-ref *g* env-stage 0 color-operand0) op
            (gfx-ref *g* env-stage 0 alpha-source0) 0 (gfx-ref *g* env-stage 0 alpha-operand0) op)
      (multiple-value-bind (r g b a kill) (run-fp :col '(0.2 0.4 0.6 0.8))
        (declare (ignore kill))
        (es-near r wr 1e-4 (format nil "op-~D r" op))
        (es-near g wg 1e-4 (format nil "op-~D g" op))
        (es-near b wb 1e-4 (format nil "op-~D b" op))
        (es-near a wa 1e-4 (format nil "op-~D a" op)))))
  ;; dot3-rgba (cop=7) and 4x scale
  (reset-state)
  (setf (aref *data* 0) (pack-rgba 255 128 128 230)
        (gfx-ref *g* env-stage 0 color-source0) 0 (gfx-ref *g* env-stage 0 color-source1) 8
        (gfx-ref *g* env-stage 0 color-op) 7
        (gfx-ref *g* env-stage 0 alpha-source0) 8 (gfx-ref *g* env-stage 0 alpha-op) 0)
  (multiple-value-bind (r g b a kill) (run-fp :col '(0.75 0.5 0.5 0.1))
    (declare (ignore kill))
    (es-near r 0.5 0.01 "dot3-rgba r")
    (es-near g 0.5 0.01 "dot3-rgba g")
    (es-near b 0.5 0.01 "dot3-rgba b")
    (es-near a 0.5 0.01 "dot3-rgba a"))
  (reset-state)
  (setf (gfx-ref *g* env-stage 0 color-source0) 0 (gfx-ref *g* env-stage 0 color-scale) 4
        (gfx-ref *g* env-stage 0 alpha-source0) 0 (gfx-ref *g* env-stage 0 alpha-scale) 4)
  (multiple-value-bind (r g b a kill) (run-fp :col '(0.1 0.2 0.3 0.2))
    (declare (ignore kill))
    (es-near r 0.4 1e-4 "scale4 r")
    (es-near g 0.8 1e-4 "scale4 g")
    (es-near b 1.0 1e-4 "scale4 b clamped")
    (es-near a 0.8 1e-4 "scale4 a")))

;;; 3. Textures: 2D (s, 1-t), projected (s/w, 1-t/w), cube (s, t, w), shadow texture compare
(defun test-textures ()
  ;; 2D projected on unit 0
  (reset-state)
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* texture 0 control) 2 ; projected
        (gfx-ref *g* env-stage 0 color-source0) 3
        (gfx-ref *g* env-stage 0 alpha-source0) 3)
  (set-tex 0 0.2 0.4 0.6 0.8)
  (multiple-value-bind (r g b a kill) (run-fp :tc01 '(1.5 0.5 0.0 0.0) :tcw '(2.0 0.0 0.0 0.0))
    (declare (ignore kill))
    (es-near *es-smp-s* 0.75 1e-5 "proj s/w")
    (es-near *es-smp-t* 0.75 1e-5 "proj 1-t/w")
    (es-near r 0.2 1e-5 "proj r")
    (es-near g 0.4 1e-5 "proj g")
    (es-near b 0.6 1e-5 "proj b")
    (es-near a 0.8 1e-5 "proj a"))
  ;; Cube on unit 0
  (reset-state)
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* texture 0 kind) (gfx-code texture-kind cube)
        (gfx-ref *g* env-stage 0 color-source0) 3
        (gfx-ref *g* env-stage 0 alpha-source0) 3)
  (run-fp :tc01 '(0.3 -0.4 0.0 0.0) :tcw '(0.8 0.0 0.0 0.0))
  (es-assert (= *es-smp-dim* (gfx-code shade-dim dim-cube)) "cube dim")
  (es-near *es-smp-s* 0.3 1e-5 "cube s")
  (es-near *es-smp-t* -0.4 1e-5 "cube t")
  (es-near *es-smp-r* 0.8 1e-5 "cube r=w")
  ;; 2D shadow compare (depth >= z -> strength, else 0)
  (reset-state)
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* texture 0 kind) (gfx-code texture-kind d2-shadow)
        (gfx-ref *g* env-stage 0 color-source0) 3
        (gfx-ref *g* env-stage 0 alpha-source0) 3)
  ;; texel depth ~ 0.5 (#x800000), strength = 0.75
  (set-tex 0 (/ 128.0 255.0) 0.0 0.0 0.75)
  (setf (aref *data* 12) 0) ; bias 0
  (multiple-value-bind (r g b a kill) (run-fp :tcw '(0.25 0.0 0.0 0.0))
    (declare (ignore g b a kill))
    (es-assert (= *es-smp-lod* (gfx-code shade-lod explicit)) "shadow explicit lod")
    (es-near r 0.75 1e-4 "shadow pass (z < depth)"))
  (multiple-value-bind (r g b a kill) (run-fp :tcw '(0.75 0.0 0.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 0.0 1e-4 "shadow fail (z > depth)")))

;;; 4. Fragment lighting (directional light + normal bump + shadow mask)
(defun test-lighting ()
  (reset-state)
  (setf (gfx-ref *g* lighting enable) 1
        (gfx-ref *g* lighting count) 1
        (gfx-ref *g* lighting order) 0
        (gfx-ref *g* light 0 directional) 1
        (gfx-ref *g* env-stage 0 color-source0) 1 ; primary light
        (gfx-ref *g* env-stage 0 alpha-source0) 1)
  ;; light 0 at (+0, +0, +1), diffuse = (0.5, 0.25, 1.0), ambient = 0, global ambient = (0.1, 0, 0)
  (setf (aref *data* 9) (pack-rgba 25 0 0 255)
        (aref *data* (+ 160 2)) (pack-rgba 128 64 255 255)
        (aref *data* (+ 160 4)) (f32-bits 0.0)
        (aref *data* (+ 160 5)) (f32-bits 0.0)
        (aref *data* (+ 160 6)) (f32-bits 1.0))
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore kill))
    (es-near r (+ (/ 128.0 255.0) (/ 25.0 255.0)) 1e-3 "lit diffuse+amb r")
    (es-near g (/ 64.0 255.0) 1e-3 "lit diffuse g")
    (es-near b 1.0 1e-3 "lit diffuse b")
    (es-near a 1.0 1e-3 "lit primary a"))
  ;; shadow mask inverted on diffuse
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* lighting shadow) 1
        (gfx-ref *g* lighting shadow-select) 0
        (gfx-ref *g* lighting shadow-mode) (logior 1 4) ; diffuse + invert
        (gfx-ref *g* light 0 shadow) 1
        (aref *data* 9) 0)
  (set-tex 0 0.25 0.5 0.75 1.0) ; inverted -> (0.75, 0.5, 0.25)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore a kill))
    (es-near r (* (/ 128.0 255.0) 0.75) 1e-3 "shadowed r")
    (es-near g (* (/ 64.0 255.0) 0.5) 1e-3 "shadowed g")
    (es-near b (* 1.0 0.25) 1e-3 "shadowed b"))
  ;; positional light + distance attenuation LUT (table 16)
  (reset-state)
  (setf (gfx-ref *g* lighting enable) 1 (gfx-ref *g* lighting count) 1
        (gfx-ref *g* light 0 directional) 0 (gfx-ref *g* light 0 distance) 1
        (gfx-ref *g* env-stage 0 color-source0) 1 (gfx-ref *g* env-stage 0 alpha-source0) 1
        (aref *data* (+ 160 2)) (pack-rgba 255 255 255 255)
        (aref *data* (+ 160 6)) (f32-bits 2.0)    ; pos=(0,0,2), view=(0,0,1) -> lv=(0,0,3), len=3
        (aref *data* (+ 160 10)) (f32-bits 0.1)   ; distance bias
        (aref *data* (+ 160 11)) (f32-bits 0.2))  ; distance scale -> sat(0.2*3 + 0.1) = 0.7
  ;; LUT 16 (at 512 + 256*16): linear ramp value = i*16, diff = 8 (positive)
  (dotimes (i 256) (setf (aref *data* (+ 512 (* 256 16) i)) (logior (min 4095 (* i 16)) (ash 8 12))))
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 0.7 0.02 "positional distance atten"))
  ;; two-sided diffuse + clamp-highlights on back-facing light
  (reset-state)
  (setf (gfx-ref *g* lighting enable) 1 (gfx-ref *g* lighting count) 1
        (gfx-ref *g* light 0 directional) 1 (gfx-ref *g* light 0 two-sided) 1
        (gfx-ref *g* env-stage 0 color-source0) 1 (gfx-ref *g* env-stage 0 alpha-source0) 1
        (aref *data* (+ 160 0)) (pack-rgba 200 100 50 255) ; spec0
        (aref *data* (+ 160 2)) (pack-rgba 255 0 0 255)    ; diffuse
        (aref *data* (+ 160 6)) (f32-bits -1.0))           ; light along -z
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 1.0 1e-3 "two-sided back-face lit"))
  ;; clamp-highlights=1 with two-sided=0 zeroes secondary specular when d=0
  (setf (gfx-ref *g* light 0 two-sided) 0
        (gfx-ref *g* lighting clamp-highlights) 1
        (gfx-ref *g* env-stage 0 color-source0) 2) ; secondary light
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 0.0 1e-4 "clamp-highlights zeroes back-face spec"))
  (setf (gfx-ref *g* lighting clamp-highlights) 0)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r (/ 200.0 255.0) 1e-3 "unclamped spec0 visible"))
  ;; geometric0=1 with h=(0,0,0) (l=(0,0,-1), v=(0,0,1)) guards hh==0 -> geo=0
  (setf (gfx-ref *g* light 0 two-sided) 1 (gfx-ref *g* light 0 geometric0) 1)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 0.0 1e-4 "geometric0 hh==0 guard"))
  ;; normal bump map: renorm=1 vs renorm=0
  (reset-state)
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* lighting enable) 1 (gfx-ref *g* lighting count) 1
        (gfx-ref *g* lighting bump) 1 (gfx-ref *g* lighting bump-select) 0 (gfx-ref *g* lighting bump-renorm) 1
        (gfx-ref *g* light 0 directional) 1
        (gfx-ref *g* env-stage 0 color-source0) 1 (gfx-ref *g* env-stage 0 alpha-source0) 1
        (aref *data* (+ 160 2)) (pack-rgba 255 255 255 255)
        (aref *data* (+ 160 6)) (f32-bits 1.0))
  ;; tex0=(1, 0.5, 1) -> bt=(1, 0, 1); renorm=1 gives surf=(1, 0, 0) -> N.L=0; renorm=0 gives surf=(1, 0, 1) -> N.L=1
  (set-tex 0 1.0 0.5 1.0 1.0)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 0.0 1e-4 "bump normal renorm=1"))
  (setf (gfx-ref *g* lighting bump-renorm) 0)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore g b a kill))
    (es-near r 1.0 1e-4 "bump normal renorm=0"))
  ;; tangent bump (bump=2) + config=8 anisotropic + all LUTs (D0/D1/spot/Fresnel/RB/RG/RR) + signed LUT + scales + geometric0/1 + shadow spec & fresnel
  (reset-state)
  (setf (gfx-ref *g* texture 0 enable) 1
        (gfx-ref *g* lighting enable) 1 (gfx-ref *g* lighting count) 1
        (gfx-ref *g* lighting config) 8
        (gfx-ref *g* lighting bump) 2 (gfx-ref *g* lighting bump-select) 0
        (gfx-ref *g* lighting shadow) 1 (gfx-ref *g* lighting shadow-select) 0
        (gfx-ref *g* lighting shadow-mode) (logior 2 8) ; shadow on specular (bit 1) & fresnel (bit 3)
        (gfx-ref *g* lighting fresnel) 3               ; primary & secondary alpha
        (gfx-ref *g* lighting lut-enable) #x7F         ; D0,D1,spot,Fresnel,RB,RG,RR
        (gfx-ref *g* lighting lut-absolute) #b1010101  ; mix of absolute and signed LUTs
        ;; inputs k=0..6: 0(N.H), 1(V.H), 4(L.spot), 2(N.V), 3(L.N), 5(aniso tangent), 0(N.H)
        (gfx-ref *g* lighting lut-input) (logior 0 (ash 1 4) (ash 4 8) (ash 2 12) (ash 3 16) (ash 5 20) (ash 0 24))
        ;; scales k=0..6: 0(1x), 1(2x), 6(0.25x), 7(0.5x), 2(4x), 3(8x), 0(1x)
        (gfx-ref *g* lighting lut-scale) (logior 0 (ash 1 4) (ash 6 8) (ash 7 12) (ash 2 16) (ash 3 20) (ash 0 24))
        (gfx-ref *g* light 0 directional) 1 (gfx-ref *g* light 0 spot) 1
        (gfx-ref *g* light 0 geometric0) 1 (gfx-ref *g* light 0 geometric1) 1 (gfx-ref *g* light 0 shadow) 1
        (gfx-ref *g* env-stage 0 color-source0) 2 (gfx-ref *g* env-stage 0 alpha-source0) 2 ; secondary RGB & A
        (aref *data* (+ 160 0)) (pack-rgba 255 255 255 255) ; spec0
        (aref *data* (+ 160 1)) (pack-rgba 255 255 255 255) ; spec1
        (aref *data* (+ 160 4)) (f32-bits 0.6) (aref *data* (+ 160 5)) (f32-bits 0.0) (aref *data* (+ 160 6)) (f32-bits 0.8)
        (aref *data* (+ 160 7)) (f32-bits 0.6) (aref *data* (+ 160 8)) (f32-bits 0.0) (aref *data* (+ 160 9)) (f32-bits 0.8))
  ;; fill LUTs 0,1,3,4,5,6,8 with constant 0.5 + negative signed diff bit (#x800000) to exercise signed diff branch
  (dolist (tbl '(0 1 3 4 5 6 8))
    (dotimes (i 256)
      (setf (aref *data* (+ 512 (* 256 tbl) i)) (logior 2048 (ash 100 12) #x800000))))
  (set-tex 0 1.0 0.5 0.5 0.5) ; shadow RGB=(1.0, 0.5, 0.5), shadow A=0.5, bt=(1, 0, 0)
  (multiple-value-bind (r g b a kill) (run-fp :quat '(0.0 0.0 0.0 1.0) :view '(0.0 0.0 1.0 0.0))
    (declare (ignore kill))
    ;; fresnel LUT gives (0.5 - 100/2047) * scale 0.5 (code 7) * shadow.a 0.5 = ~0.113
    (es-near a 0.113 0.005 "fresnel * shadow.a")
    ;; with negative LUT diff (#x800000): d0=0.458, d1=0.958, rr=0.458, rg=3.814, rb=1.844,
    ;; geo=0.8/3.6=0.2222, shadow=(1,0.5,0.5), spot=0.1128 -> r=0.02248, g=0.05153, b=0.02788
    (es-near r 0.02248 1e-3 "full LUT/aniso/geo/shadow specular r")
    (es-near g 0.05153 1e-3 "full LUT/aniso/geo/shadow specular g")
    (es-near b 0.02788 1e-3 "full LUT/aniso/geo/shadow specular b")))

;;; 5. Procedural texture (linear filter + separate alpha + noise)
(defun test-proctex ()
  (reset-state)
  (setf (gfx-ref *g* proctex enable) 1
        (gfx-ref *g* proctex coordinate) 0
        (gfx-ref *g* proctex u-clamp) 1
        (gfx-ref *g* proctex v-clamp) 1
        (gfx-ref *g* proctex color-combiner) 4 ; (u+v)/2
        (gfx-ref *g* proctex alpha-combiner) 0 ; u
        (gfx-ref *g* proctex separate-alpha) 1
        (gfx-ref *g* proctex filter) 1
        (gfx-ref *g* env-stage 0 color-source0) 6 ; unit 3 = proctex
        (gfx-ref *g* env-stage 0 alpha-source0) 6)
  ;; header at 6656: width-1 = 63.0, offset = 0.0
  (setf (aref *data* (+ 6656 6)) (f32-bits 63.0)
        (aref *data* (+ 6656 7)) (f32-bits 0.0))
  ;; LUTs at 6656 + 8: color map (128..255) linear ramp, alpha map (256..383) linear ramp,
  ;; color table (384..639) r = 4*i, g = 255 - 4*i, b = 128, diff table (640..895) = 0
  (dotimes (i 128)
    (setf (aref *data* (+ 6656 8 128 i)) (logior (* i 32) (ash 32 12))
          (aref *data* (+ 6656 8 256 i)) (logior (* i 32) (ash 32 12))))
  (dotimes (i 256)
    (setf (aref *data* (+ 6656 8 384 i)) (pack-rgba (min 255 (* i 4)) (max 0 (- 255 (* i 4))) 128 255)
          (aref *data* (+ 6656 8 640 i)) 0))
  ;; at u=0.5, v=0.5: comb=0.5, map~0.5, index~31.5 -> i=31 -> r=124/255, g=131/255, b=128/255, a~0.5
  (multiple-value-bind (r g b a kill) (run-fp :tc01 '(0.5 0.5 0.0 0.0))
    (declare (ignore kill))
    (es-near r (/ 124.0 255.0) 0.02 "proctex r")
    (es-near g (/ 131.0 255.0) 0.02 "proctex g")
    (es-near b (/ 128.0 255.0) 0.01 "proctex b")
    (es-near a 0.5 0.02 "proctex separate alpha"))
  ;; linear filter with non-zero positive and negative signed diffs in dw (640+i)
  ;; cw[31] = (100, 100, 128, 255), dw[31] = (+10, -10, 0, 0); frac ~ 0.5 -> +10*2*0.5 = +10 / -10
  (setf (aref *data* (+ 6656 8 384 31)) (pack-rgba 100 100 128 255)
        (aref *data* (+ 6656 8 640 31)) (pack-rgba 10 (logand -10 255) 0 0))
  (multiple-value-bind (r g b a kill) (run-fp :tc01 '(0.5 0.5 0.0 0.0))
    (declare (ignore b a kill))
    (es-near r (/ 110.0 255.0) 0.02 "proctex linear +diff r")
    (es-near g (/ 90.0 255.0) 0.02 "proctex linear -diff g"))
  ;; nearest filter (filter=0) + noise=1 + u-shift=1 / v-shift=2 + coordinate=1 & 2
  (dotimes (i 128) (setf (aref *data* (+ 6656 8 i)) (logior (* i 32) (ash 32 12)))) ; noise LUT
  (setf (aref *data* (+ 6656 0)) (f32-bits 400.0) (aref *data* (+ 6656 1)) (f32-bits -300.0)
        (aref *data* (+ 6656 2)) (f32-bits 0.1)   (aref *data* (+ 6656 3)) (f32-bits 0.2)
        (aref *data* (+ 6656 4)) (f32-bits 2.0)   (aref *data* (+ 6656 5)) (f32-bits 3.0)
        (gfx-ref *g* proctex filter) 0
        (gfx-ref *g* proctex noise) 1
        (gfx-ref *g* proctex u-shift) 1 (gfx-ref *g* proctex v-shift) 2
        (gfx-ref *g* proctex u-clamp) 3 (gfx-ref *g* proctex v-clamp) 2
        (gfx-ref *g* proctex separate-alpha) 0)
  (dolist (coord '(0 1 2))
    (setf (gfx-ref *g* proctex coordinate) coord)
    (multiple-value-bind (r g b a kill) (run-fp :tc01 '(0.4 0.6 0.7 0.3) :tc2 '(0.5 0.8 0.0 0.0))
      (declare (ignore kill))
      (es-assert (and (<= 0.0 r 1.0) (<= 0.0 g 1.0) (<= 0.0 b 1.0) (<= 0.0 a 1.0))
                 (format nil "proctex noise/shift/nearest coord=~D in [0,1]" coord))))
  ;; all 5 clamp modes (0..4) using identity map + color-combiner 0 (u) + nearest filter
  ;; map[i] = i*32 + diff 32 (~x), width-1 = 255.0 -> color table[i] = (i, i, i, 255)
  (setf (gfx-ref *g* proctex noise) 0 (gfx-ref *g* proctex u-shift) 0 (gfx-ref *g* proctex v-shift) 0
        (gfx-ref *g* proctex coordinate) 0 (gfx-ref *g* proctex color-combiner) 0
        (aref *data* (+ 6656 6)) (f32-bits 255.0))
  (dotimes (i 256) (setf (aref *data* (+ 6656 8 384 i)) (pack-rgba i i i 255)))
  (dolist (spec '((0 1.25 0.0) (1 1.25 1.0) (2 1.25 0.25) (3 1.25 0.75) (3 2.25 0.25) (4 0.25 0.0) (4 0.75 1.0)))
    (destructuring-bind (cm uval want) spec
      (setf (gfx-ref *g* proctex u-clamp) cm (gfx-ref *g* proctex v-clamp) 1)
      (multiple-value-bind (r g b a kill) (run-fp :tc01 (list uval 0.5 0.0 0.0))
        (declare (ignore g b a kill))
        (es-near r want 0.02 (format nil "proctex clamp=~D u=~,2F" cm uval)))))
  ;; all 10 color combiners (0..9) at (u=0.3, v=0.4) where sqrt(u^2+v^2) = 0.5
  (setf (gfx-ref *g* proctex u-clamp) 1 (gfx-ref *g* proctex v-clamp) 1)
  (dolist (spec '((0 0.3) (1 0.09) (2 0.4) (3 0.16) (4 0.35) (5 0.125) (6 0.5) (7 0.3) (8 0.4) (9 0.425)))
    (destructuring-bind (cb want) spec
      (setf (gfx-ref *g* proctex color-combiner) cb)
      (multiple-value-bind (r g b a kill) (run-fp :tc01 '(0.3 0.4 0.0 0.0))
        (declare (ignore g b a kill))
        (es-near r want 0.02 (format nil "proctex combiner=~D" cb))))))

;;; 6. Depth-LUT fog (normal and flipped)
(defun test-fog ()
  (reset-state)
  (setf (gfx-ref *g* fog enable) 1
        (gfx-ref *g* fog source) (gfx-code fog-source depth-lut)
        (gfx-ref *g* fog-depth flip) 0
        (gfx-ref *g* env-stage 0 color-source0) 0
        (gfx-ref *g* env-stage 0 alpha-source0) 0)
  (setf (aref *data* 7) (pack-rgba 0 0 255 255)) ; blue fog
  ;; at z = 0.5 -> index = 64.0 -> entry 64 has value = 1024 (~0.5), delta = 0
  (setf (aref *data* (+ 16 64)) 1024)
  (multiple-value-bind (r g b a kill) (run-fp :col '(1.0 0.0 0.0 0.75) :frag '(0.5 0.5 0.5 1.0))
    (declare (ignore kill))
    (es-near r 0.5 1e-3 "fog r")
    (es-near g 0.0 1e-3 "fog g")
    (es-near b 0.5 1e-3 "fog b")
    (es-near a 0.75 1e-4 "fog preserves alpha"))
  ;; fog-depth flip=1 with positive and negative signed 16-bit delta
  ;; z = 0.24609375 -> d = 1 - z = 0.75390625 -> index = 96.5 -> i=96, f=0.5
  (setf (gfx-ref *g* fog-depth flip) 1
        (aref *data* (+ 16 96)) (logior 1024 (ash 512 16))) ; k = (1024 + 512*0.5)/2047 = 1280/2047
  (multiple-value-bind (r g b a kill) (run-fp :col '(1.0 0.0 0.0 0.75) :frag '(0.5 0.5 0.24609375 1.0))
    (declare (ignore g a kill))
    (es-near r (/ 1280.0 2047.0) 1e-3 "fog flip +delta r")
    (es-near b (- 1.0 (/ 1280.0 2047.0)) 1e-3 "fog flip +delta b"))
  (setf (aref *data* (+ 16 96)) (logior 1024 (ash (logand -512 #xFFFF) 16))) ; k = (1024 - 256)/2047 = 768/2047
  (multiple-value-bind (r g b a kill) (run-fp :col '(1.0 0.0 0.0 0.75) :frag '(0.5 0.5 0.24609375 1.0))
    (declare (ignore g a kill))
    (es-near r (/ 768.0 2047.0) 1e-3 "fog flip -delta r")
    (es-near b (- 1.0 (/ 768.0 2047.0)) 1e-3 "fog flip -delta b")))

;;; 7. Alpha test across all 8 compare ops
(defun test-alpha-test ()
  (reset-state)
  (setf (gfx-ref *g* alpha-test enable) 1
        (gfx-ref *g* env-stage 0 color-source0) 0
        (gfx-ref *g* env-stage 0 alpha-source0) 0
        (aref *data* 8) 128)
  (dolist (op '(0 1 2 3 4 5 6 7))
    (setf (gfx-ref *g* alpha-test compare) op)
    (dolist (a '(64 128 192))
      (let ((want-pass (case op
                         (0 nil) (1 (< a 128)) (2 (= a 128)) (3 (<= a 128))
                         (4 (> a 128)) (5 (/= a 128)) (6 (>= a 128)) (t t))))
        (multiple-value-bind (r g b out-a kill) (run-fp :col (list 1.0 1.0 1.0 (/ (float a 1.0) 255.0)))
          (declare (ignore r g b out-a))
          (es-assert (= kill (if want-pass 0 1))
                     (format nil "alpha-test op=~D a=~D kill=~D want=~D" op a kill (if want-pass 0 1))))))))

;;; 8. Key hash sensitivity
(defun test-key ()
  (reset-state)
  (let ((k0 (env-shade-key *g*)))
    (setf (gfx-ref *g* lighting enable) 1)
    (let ((k1 (env-shade-key *g*)))
      (setf (gfx-ref *g* proctex enable) 1)
      (let ((k2 (env-shade-key *g*)))
        (es-assert (/= k0 k1) "env-shade-key changes on lighting")
        (es-assert (/= k1 k2) "env-shade-key changes on proctex")))))

(test-vs)
(test-combiner)
(test-textures)
(test-lighting)
(test-proctex)
(test-fog)
(test-alpha-test)
(test-key)
(format t "present_envshade: all checks passed (~D checks)~%" *es-checks*)
