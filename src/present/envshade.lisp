;;;; envshade.lisp - the texture-environment stages of the abstract state lowered via core:grv (src/core/gfx/envshade.lisp) + grvspv.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A GPU whose fragments are coloured by fixed-function combiner stages
;;;; describes them in the abstract state (src/core/gfx/gfx.lisp: ENV-STAGE,
;;;; ENV-BUFFER, LIGHTING, LIGHT, SHADOW-TEXTURE, PROCTEX, FOG, FOG-LUT,
;;;; FOG-DEPTH, ALPHA-TEST, textures 0-2). Host-neutral core:grv graphs are
;;;; built in src/core/gfx/envshade.lisp and lowered to SPIR-V through
;;;; src/isel/grvspv.lisp:
;;;;
;;;;   vertex inputs   location 0 the clip position, 1 the colour, 2 texture
;;;;                   coordinates 0 and 1 (s0 t0 s1 t1), 3 texture
;;;;                   coordinate 2 (s2 t2), 4 the normal's quaternion, 5
;;;;                   the view vector (x y z), 6 tcw (w0), each a vec4
;;;;   textures        set 0, binding u: unit u's combined image sampler
;;;;                   (u 0-2), sampled at (s, 1 - t): row 0 of the image is
;;;;                   the texture's top
;;;;   data block      set 1, binding 2 (a storage buffer at a dynamic offset,
;;;;                   host-vkp-bind-gcn), 32-bit words: 0-5 the stages'
;;;;                   constants (#xAABBGGRR), 6 the buffer's first colour, 7
;;;;                   the fog colour, 8 the alpha reference (0-255), 9 the
;;;;                   lighting's ambient colour, 12 shadow depth bias,
;;;;                   16-143 the fog table (value bits 0-15, s16 delta bits
;;;;                   16-31), 160 + 16*n light n, 512 + 256*k lighting LUT k,
;;;;                   6656+ procedural texture header (8 f32) + 896 LUT words

(in-package :present)

(defun present-env-key (g)
  "the hash of what the fragment shader of state G is written from"
  (declare (type gfx g))
  (env-shade-key g))

(defun present-env-module (a device g kind)
  "the vertex shader (KIND 0) or the fragment shader of state G (KIND 1) lowered from core:grv -> handle, or 0"
  (declare (type vk-arena a) (type (unsigned-byte 64) device) (type gfx g) (type u8 kind))
  (let ((n 0))
    (declare (type u32 n))
    (if (= kind 0)
        (when (= (env-shade-vs-graph) 1)
          (env-shade-vs-iface isel:*gs-iface*)
          (setq n (isel:grvspv-compile-iface (gfx-code shade-stage vertex))))
        (when (= (env-shade-fp-graph g) 1)
          (env-shade-fp-iface isel:*gs-iface*)
          (setq n (isel:grvspv-compile-iface (gfx-code shade-stage fragment)
                                             :sb-set 1 :sb-base 1 :sb-readonly 1))))
    (if (= n 0)
        0
        (let ((code (vk-alloc a "uint32_t" n)))
          (if (= (vka-overflow a) 1)
              0
              (progn
                (dotimes (i n)
                  (vk-set a "uint32_t" (vk-elt "uint32_t" code i) (aref isel:*gs-words* i)))
                (vk-emit-shader-module a device code (* 4 n))))))))

(defun present-env-stage-data (p g lut ptlut)
  "pack core:gfx texture-environment, fog, lighting (LUT) and proctex (PTLUT) block into P's upload buffer, bound -> 1 or 0"
  (declare (type present p) (type gfx g) (type (simple-array u32 (6144)) lut) (type (simple-array u32 (896)) ptlut))
  (let ((at (present-reserve-gcn-data p)))
    (declare (type u32 at))
    (when (= at #xFFFFFFFF) (return-from present-env-stage-data 0))
    (dotimes (s 6) (host-vkp-put32 (+ at (* 4 s)) (gfx-ref g env-stage s constant)))
    (host-vkp-put32 (+ at 24) (gfx-ref g env-buffer color))
    (host-vkp-put32 (+ at 28) (logior (gfx-ref g fog r) (ash (gfx-ref g fog g) 8) (ash (gfx-ref g fog b) 16) #xFF000000))
    (host-vkp-put32 (+ at 32) (min 255 (floor (+ (* (gfx-ref g alpha-test reference) 255.0) 0.5))))
    (dotimes (i 128)
      (host-vkp-put32 (+ at 64 (* 4 i))
                      (logior (ldb (byte 16 0) (gfx-ref g fog-lut i value))
                              (ash (ldb (byte 16 0) (gfx-ref g fog-lut i delta)) 16))))
    (host-vkp-put32 (+ at 36) (gfx-ref g lighting ambient))
    (host-vkp-put32 (+ at 48) (gfx-ref g shadow-texture bias))
    (when (= (gfx-ref g proctex enable) 1)
      (let ((b (+ at (* 4 6656))))
        (declare (type u32 b))
        (macrolet ((pf (off val) `(host-vkp-put32 (+ b ,off) (f32-bits ,val))))
          (pf 0 (gfx-ref g proctex u-amplitude)) (pf 4 (gfx-ref g proctex v-amplitude))
          (pf 8 (gfx-ref g proctex u-phase)) (pf 12 (gfx-ref g proctex v-phase))
          (pf 16 (gfx-ref g proctex u-frequency)) (pf 20 (gfx-ref g proctex v-frequency))
          (pf 24 (float (- (max (gfx-ref g proctex width) 1) 1) 1.0)) (pf 28 (float (gfx-ref g proctex offset) 1.0)))
        (dotimes (i 896) (host-vkp-put32 (+ b 32 (* 4 i)) (aref ptlut i)))))
    (if (= (gfx-ref g lighting enable) 0)
        (setf (pr-upload p) (+ at (if (= (gfx-ref g proctex enable) 1) (* 4 (+ 6656 8 896)) 576)))
        (progn
          (dotimes (n 8)
            (let ((b (+ at 640 (* 64 n))))
              (declare (type u32 b))
              (macrolet ((pu (off val) `(host-vkp-put32 (+ b ,off) ,val))
                         (pf (off val) `(host-vkp-put32 (+ b ,off) (f32-bits ,val))))
                (pu 0 (gfx-ref g light n specular0)) (pu 4 (gfx-ref g light n specular1))
                (pu 8 (gfx-ref g light n diffuse)) (pu 12 (gfx-ref g light n ambient))
                (pf 16 (gfx-ref g light n x)) (pf 20 (gfx-ref g light n y)) (pf 24 (gfx-ref g light n z))
                (pf 28 (gfx-ref g light n spot-x)) (pf 32 (gfx-ref g light n spot-y)) (pf 36 (gfx-ref g light n spot-z))
                (pf 40 (gfx-ref g light n distance-bias)) (pf 44 (gfx-ref g light n distance-scale)))))
          (dotimes (i 6144) (host-vkp-put32 (+ at 2048 (* 4 i)) (aref lut i)))
          (setf (pr-upload p) (+ at (if (= (gfx-ref g proctex enable) 1) (* 4 (+ 6656 8 896)) (+ 2048 (* 4 6144)))))))
    (host-vkp-bind-gcn at)
    1))

(defmacro present-env-upload-vertices (p words nwords)
  "upload NWORDS u32 vertex words into P's upload buffer -> byte offset or #xFFFFFFFF"
  (let ((pv (gensym "P")) (wv (gensym "W")) (nv (gensym "N")) (at (gensym "AT")) (i (gensym "I")))
    `(let* ((,pv ,p) (,wv ,words) (,nv ,nwords) (,at (present-upload-block ,pv (* 4 ,nv))))
       (declare (type present ,pv) (type u32 ,nv ,at))
       (unless (= ,at #xFFFFFFFF)
         (dotimes (,i ,nv) (host-vkp-put32 (+ ,at (* 4 ,i)) (aref ,wv ,i))))
       ,at)))
