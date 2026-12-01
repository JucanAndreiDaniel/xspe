;;;; texture.lisp - NV4097 textures: the 16 fragment and 4 vertex texture units, decoded into the abstract state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every texture register write re-derives its unit's TEXTURE and SAMPLER
;;;; elements of the abstract state (src/core/gfx.lisp): unit i (0..15) is
;;;; fragment texture i, unit 16 + i vertex texture i. Register layout per
;;;; unit (fragment: #x1A00 + #x20 i; vertex: #x0900 + #x20 i):
;;;;
;;;;   OFFSET       byte offset in the location (bit 31 ignored)
;;;;   FORMAT       location + 1 (0..1), cubemap 2, border 3 (0: the texels
;;;;                include a border), dimension 4..7, format 8..15 (with LN
;;;;                #x20: linear rows, UN #x40: unnormalised coordinates),
;;;;                mipmap levels 16..31
;;;;   ADDRESS      wrap s 0..3, anisotropic bias 4..7, wrap t 8..11, unsigned
;;;;                remap 12..15 (1: biased, x*2-1), wrap r 16..19, gamma
;;;;                (sRGB) R G B A 20..23, signed remap 24..27, depth compare
;;;;                function 28..31
;;;;   CONTROL0     enable 31, min LOD 19..30, max LOD 7..18 (unsigned 4.8),
;;;;                max anisotropy 4..6, alpha kill 2
;;;;   CONTROL1     the remap (below); vertex units have none
;;;;   FILTER       LOD bias 0..12 (signed 4.8), convolution 13..15, min
;;;;                filter 16..18, mag filter 24..26, signed A R G B 28..31
;;;;   IMAGE_RECT   width 16..31, height 0..15
;;;;   BORDER_COLOR A8R8G8B8
;;;;   CONTROL3     (#x1840 + 4 i) pitch 0..19, depth 20..31
;;;;
;;;; The remap, bits 0..7: the source (A 0, R 1, G 2, B 3) of each output A
;;;; R G B (two bits each, A lowest); bits 8..15: what each output gets
;;;; (zero 0, one 1, the source 2). The source channels are the format's
;;;; (CHANNELS, src/isa/rsx/format.lisp); the abstract state's swizzle
;;;; names them r g b a. Float formats ignore it (identity); the 16-bit-block
;;;; formats (X16, Y16_X16, HILO8, HILO_S8) and Y16_X16_FLOAT take it in
;;;; 16-bit units, with the high half choosing R-G-R-G or R-R-R-G. A depth
;;;; format with a compare function other than never and always (and no
;;;; alpha kill) is a shadow texture; its compare compares the texel with
;;;; the reference (Vulkan's the other way round), so the function is
;;;; mirrored. Facts: .claude/skills/ps3-rsx/references/formats.md.

(in-package :isa.rsx)

;; the registers first (REG needs them); the methods below give them bodies
(define-rsx-registers
  (NV4097_SET_TEXTURE_OFFSET (#x1A00 16 #x20)) (NV4097_SET_TEXTURE_FORMAT (#x1A04 16 #x20))
  (NV4097_SET_TEXTURE_ADDRESS (#x1A08 16 #x20)) (NV4097_SET_TEXTURE_CONTROL0 (#x1A0C 16 #x20))
  (NV4097_SET_TEXTURE_CONTROL1 (#x1A10 16 #x20)) (NV4097_SET_TEXTURE_FILTER (#x1A14 16 #x20))
  (NV4097_SET_TEXTURE_IMAGE_RECT (#x1A18 16 #x20)) (NV4097_SET_TEXTURE_BORDER_COLOR (#x1A1C 16 #x20))
  (NV4097_SET_TEXTURE_CONTROL2 (#x0B00 16 4) "anisotropy and LOD fine control: not modelled")
  (NV4097_SET_TEXTURE_CONTROL3 (#x1840 16 4))
  (NV4097_SET_VERTEX_TEXTURE_OFFSET (#x0900 4 #x20)) (NV4097_SET_VERTEX_TEXTURE_FORMAT (#x0904 4 #x20))
  (NV4097_SET_VERTEX_TEXTURE_ADDRESS (#x0908 4 #x20)) (NV4097_SET_VERTEX_TEXTURE_CONTROL0 (#x090C 4 #x20))
  (NV4097_SET_VERTEX_TEXTURE_CONTROL3 (#x0910 4 #x20)) (NV4097_SET_VERTEX_TEXTURE_FILTER (#x0914 4 #x20))
  (NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT (#x0918 4 #x20))
  (NV4097_SET_VERTEX_TEXTURE_BORDER_COLOR (#x091C 4 #x20)))

(define-rsx-enum address-mode
  (repeat 1) (mirrored-repeat 2) (clamp-to-edge 3) (clamp-to-border 4) (clamp 5)
  (mirror-clamp-to-edge 6) (mirror-once-clamp-to-border 7) (mirror-once-clamp 8))

(defun rsx-fixed (value bits frac signed)
  "a BITS-wide fixed-point VALUE with FRAC fraction bits as a float"
  (declare (type u32 value) (type u8 bits frac) (type u1 signed))
  (let ((v (ldb (byte bits 0) value)))
    (/ (float (if (and (= signed 1) (logbitp (- bits 1) v)) (- v (ash 1 bits)) v) 1.0)
       (float (ash 1 frac) 1.0))))

(defun rsx-anisotropy (code)
  "CONTROL0 bits 4..6 as a sample count"
  (declare (type u8 code))
  (case code (0 1.0) (1 2.0) (2 4.0) (3 6.0) (4 8.0) (5 10.0) (6 12.0) (otherwise 16.0)))

(defun rsx-remap-low (format remap)
  "the remap's low byte (the sources) as the format takes it"
  (declare (type u32 format remap))
  (let ((lo (ldb (byte 8 0) remap)) (over (/= (ldb (byte 16 16) remap) 0)))
    (case format
      ((#x9A #x9B #x9C) #xE4)
      (#x9F (if over #x56 #x66))
      ((#x94 #x95 #x98 #x99)
       (case lo (#xE4 (if over #x56 #x66)) (#x4E (if over #xA9 #x99)) (#xEE #xAA) (#x44 #x55) (otherwise lo)))
      (otherwise lo))))

(defun rsx-remap-swizzle (lo hi k)
  "the swizzle (canonical component-swizzle) of output K (0 A, 1 R, 2 G, 3 B) of a remap"
  (declare (type u8 lo hi k))
  (case (ldb (byte 2 (* 2 k)) hi)
    (0 (gfx-code component-swizzle zero))
    (1 (gfx-code component-swizzle one))
    (otherwise (case (ldb (byte 2 (* 2 k)) lo)
                 (0 (gfx-code component-swizzle a)) (1 (gfx-code component-swizzle r))
                 (2 (gfx-code component-swizzle g)) (otherwise (gfx-code component-swizzle b))))))

(defun rsx-argb-to-rgba (m)
  "a 4-bit mask over A R G B (A in bit 0) as one over R G B A (R in bit 0)"
  (declare (type u8 m))
  (logior (ldb (byte 3 1) m) (ash (ldb (byte 1 0) m) 3)))

(defun rsx-remap-mask (lo hi m)
  "MASK (over source channels A R G B) carried through the remap to the outputs, over A R G B"
  (declare (type u8 lo hi m))
  (let ((out 0))
    (declare (type u8 out))
    (dotimes (k 4)
      (when (and (= (ldb (byte 2 (* 2 k)) hi) 2) (logbitp (ldb (byte 2 (* 2 k)) lo) m))
        (setq out (logior out (ash 1 k)))))
    out))

(defun rsx-mirror-compare (zfunc)
  "the canonical compare-op of a texture compare function (texel OP reference), mirrored"
  (declare (type u8 zfunc))
  (case zfunc (1 (gfx-code compare-op greater)) (3 (gfx-code compare-op greater-or-equal))
    (4 (gfx-code compare-op less)) (6 (gfx-code compare-op less-or-equal)) (otherwise zfunc)))

(defun rsx-min-filter (rsx i code)
  "sampler I's min filter and mipmap mode from FILTER bits 16..18"
  (declare (type rsx rsx) (type u8 i code))
  (let ((gfx (rsx-gfx rsx)))
    (setf (gs sampler i min-filter) (case code ((2 4 6) (gfx-code filter linear))
                                      (7 (gfx-code filter convolution))
                                      (otherwise (gfx-code filter nearest)))
          (gs sampler i mipmap-mode) (case code ((3 4) (gfx-code mipmap-mode nearest))
                                       ((5 6) (gfx-code mipmap-mode linear))
                                       (otherwise (gfx-code mipmap-mode none))))
    nil))

(defun rsx-texture-levels (f width height levels)
  "LEVELS clamped to what WIDTH x HEIGHT has (a DXT texture stops at a 4-texel side)"
  (declare (type u8 f) (type u16 width height levels))
  (let* ((dxt (<= #x86 f #x88))
         (side (if dxt (max 1 (floor (min width height) 4)) (max 1 width height))))
    (max 1 (min levels (integer-length side)))))

(defrsx-derive rsx-derive-texture-unit ((u u8) (offset u32) (format u32) (address u32) (control0 u32)
                                        (control1 u32) (filter u32) (rect u32) (border u32) (control3 u32))
  "texture unit U from its registers (a vertex unit passes the remap identity and no gamma)"
  (let* ((f (ldb (byte 8 8) format))
         (code (rsx-texture-format-code f))
         (cube (ldb (byte 1 2) format))
         (dim (ldb (byte 4 4) format))
         (width (max 1 (ldb (byte 16 16) rect)))
         (height (if (= dim 1) 1 (max 1 (ldb (byte 16 0) rect))))
         (zfunc (ldb (byte 4 28) address))
         (kill (ldb (byte 1 2) control0))
         (shadow (and (<= #x90 (logand f #x9F) #x93) (/= zfunc 0) (/= zfunc 7) (= kill 0)))
         (lo (rsx-remap-low (logand f #x9F) control1))
         (hi (ldb (byte 8 8) control1))
         (signed (rsx-remap-mask lo hi (ldb (byte 4 28) filter)))         ; over outputs A R G B
         (gamma (logand (ldb (byte 4 20) address) (lognot (rsx-argb-to-rgba signed))))
         (bx2 (if (= (ldb (byte 4 12) address) 1)
                  (logand (rsx-argb-to-rgba (rsx-remap-mask lo hi #xF))
                          (lognot (logior (rsx-argb-to-rgba signed) gamma)))
                  0)))
    (setf (gs texture u enable) (b2i (and (= (ldb (byte 1 31) control0) 1) (/= code 0)))
          (gs texture u kind) (cond ((= code 0) (gfx-code texture-kind none))
                                    ((= dim 3) (gfx-code texture-kind d3))
                                    ((= cube 1) (if shadow (gfx-code texture-kind cube-shadow)
                                                    (gfx-code texture-kind cube)))
                                    (shadow (gfx-code texture-kind d2-shadow))
                                    (t (gfx-code texture-kind d2)))
          (gs texture u format) code
          (gs texture u address) (rsx-address rsx (if (= (ldb (byte 2 0) format) 2) 1 0) (ldb (byte 31 0) offset))
          (gs texture u layout) (if (or (logbitp 5 f) (<= #x86 (logand f #x9F) #x88))
                                    (gfx-code texture-layout linear)
                                    (gfx-code texture-layout morton))
          ;; a DXT texture without LN is packed, its pitch register ignored [RPCS3]
          (gs texture u pitch) (if (and (<= #x86 (logand f #x9F) #x88) (not (logbitp 5 f)))
                                   0
                                   (ldb (byte 20 0) control3))
          (gs texture u width) width
          (gs texture u height) height
          (gs texture u depth) (if (= dim 3) (max 1 (ldb (byte 12 20) control3)) 1)
          (gs texture u levels) (rsx-texture-levels (logand f #x9F) width height (ldb (byte 16 16) format))
          (gs texture u border) (- 1 (ldb (byte 1 3) format))
          (gs texture u swizzle-r) (rsx-remap-swizzle lo hi 1)
          (gs texture u swizzle-g) (rsx-remap-swizzle lo hi 2)
          (gs texture u swizzle-b) (rsx-remap-swizzle lo hi 3)
          (gs texture u swizzle-a) (rsx-remap-swizzle lo hi 0)
          (gs texture u srgb) gamma
          (gs texture u unnormalized) (ldb (byte 1 6) f)
          (gs texture u control) (logior bx2 (ash (rsx-argb-to-rgba signed) 4)
                                         (ash (ldb (byte 1 6) f) 12) (ash kill 13)))
    (setf (gs sampler u address-u) (rsx->gfx address-mode (ldb (byte 4 0) address))
          (gs sampler u address-v) (rsx->gfx address-mode (ldb (byte 4 8) address))
          (gs sampler u address-w) (rsx->gfx address-mode (ldb (byte 4 16) address))
          (gs sampler u mag-filter) (case (ldb (byte 3 24) filter)
                                      (2 (gfx-code filter linear)) (4 (gfx-code filter convolution))
                                      (otherwise (gfx-code filter nearest)))
          (gs sampler u lod-bias) (rsx-fixed filter 13 8 1)
          (gs sampler u min-lod) (rsx-fixed (ldb (byte 12 19) control0) 12 8 0)
          (gs sampler u max-lod) (rsx-fixed (ldb (byte 12 7) control0) 12 8 0)
          (gs sampler u anisotropy) (rsx-anisotropy (ldb (byte 3 4) control0))
          (gs sampler u compare-enable) (b2i shadow)
          (gs sampler u compare) (rsx-mirror-compare zfunc)
          (gs sampler u border-r) (rsx-unorm8 border 16) (gs sampler u border-g) (rsx-unorm8 border 8)
          (gs sampler u border-b) (rsx-unorm8 border 0) (gs sampler u border-a) (rsx-unorm8 border 24))
    (rsx-min-filter rsx u (ldb (byte 3 16) filter))))

(defun rsx-derive-texture (rsx i)
  "fragment texture unit I (0..15)"
  (declare (type rsx rsx) (type u16 i))
  (rsx-derive-texture-unit rsx i (mreg NV4097_SET_TEXTURE_OFFSET i) (mreg NV4097_SET_TEXTURE_FORMAT i)
                           (mreg NV4097_SET_TEXTURE_ADDRESS i) (mreg NV4097_SET_TEXTURE_CONTROL0 i)
                           (mreg NV4097_SET_TEXTURE_CONTROL1 i) (mreg NV4097_SET_TEXTURE_FILTER i)
                           (mreg NV4097_SET_TEXTURE_IMAGE_RECT i) (mreg NV4097_SET_TEXTURE_BORDER_COLOR i)
                           (mreg NV4097_SET_TEXTURE_CONTROL3 i)))

(defun rsx-derive-vertex-texture (rsx i)
  "vertex texture unit I (0..3), abstract unit 16 + I: no remap, no gamma, no signed channels"
  (declare (type rsx rsx) (type u16 i))
  (rsx-derive-texture-unit rsx (+ 16 i) (mreg NV4097_SET_VERTEX_TEXTURE_OFFSET i)
                           (mreg NV4097_SET_VERTEX_TEXTURE_FORMAT i)
                           (logand (mreg NV4097_SET_VERTEX_TEXTURE_ADDRESS i) #xF000FFFF)
                           (mreg NV4097_SET_VERTEX_TEXTURE_CONTROL0 i) #xAAE4
                           (logand (mreg NV4097_SET_VERTEX_TEXTURE_FILTER i) #x0FFFFFFF)
                           (mreg NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT i)
                           (mreg NV4097_SET_VERTEX_TEXTURE_BORDER_COLOR i)
                           (mreg NV4097_SET_VERTEX_TEXTURE_CONTROL3 i)))

(defmethods-rsx ((NV4097_SET_TEXTURE_OFFSET (#x1A00 16 #x20)) (NV4097_SET_TEXTURE_FORMAT (#x1A04 16 #x20))
                 (NV4097_SET_TEXTURE_ADDRESS (#x1A08 16 #x20)) (NV4097_SET_TEXTURE_CONTROL0 (#x1A0C 16 #x20))
                 (NV4097_SET_TEXTURE_CONTROL1 (#x1A10 16 #x20)) (NV4097_SET_TEXTURE_FILTER (#x1A14 16 #x20))
                 (NV4097_SET_TEXTURE_IMAGE_RECT (#x1A18 16 #x20))
                 (NV4097_SET_TEXTURE_BORDER_COLOR (#x1A1C 16 #x20))
                 (NV4097_SET_TEXTURE_CONTROL3 (#x1840 16 4)))
    (value i)
  (rsx-derive-texture rsx i))

(defmethods-rsx ((NV4097_SET_VERTEX_TEXTURE_OFFSET (#x0900 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_FORMAT (#x0904 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_ADDRESS (#x0908 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_CONTROL0 (#x090C 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_CONTROL3 (#x0910 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_FILTER (#x0914 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT (#x0918 4 #x20))
                 (NV4097_SET_VERTEX_TEXTURE_BORDER_COLOR (#x091C 4 #x20)))
    (value i)
  (rsx-derive-vertex-texture rsx i))

;;; ---- where a texture's texels lie in guest memory --------------------------------------------------

;; A face holds its levels one after another, each half the last (at least
;; one texel). A linear level's block rows are PITCH bytes apart (the
;; packed width when PITCH is 0), the same pitch at every level; with
;; border texels (only linear textures here) a level has a texel more on
;; every side. A swizzled level is a Morton-ordered power-of-two block
;; array. Cube faces follow each other, a swizzled cube's aligned to 128
;; bytes. DXT blocks are 4 x 4 texels, always in rows: with LN at the
;; pitch, without it packed (pitch 0 in the abstract state: each level's
;; rows as long as its blocks, faces aligned to 128 bytes as a swizzled
;; texture's) [RPCS3] (docs/refs.md).

(defmacro define-rsx-format-block-side ()
  `(defun rsx-format-block-side (code)
     "the texels on a side of a block of format CODE: 4 for DXT, else 1"
     (declare (type u32 code))
     (case code
       (,(loop for x in *texfmts* when (and (>= (tf-code x) #x10000) (tf-codec x)) collect (tf-code x)) 4)
       (otherwise 1))))
(define-rsx-format-block-side)

(defun rsx-level-extent (size level)
  (declare (type u32 size) (type u8 level))
  (max 1 (ash size (- level))))

(defun rsx-level-blocks (code size level)
  "blocks along a side SIZE texels long at LEVEL"
  (declare (type u32 code size) (type u8 level))
  (let ((side (rsx-format-block-side code)))
    (floor (+ (rsx-level-extent size level) side -1) side)))

(defun rsx-texture-row-bytes (code layout width pitch level)
  "the bytes from one block row to the next at LEVEL"
  (declare (type u32 code width pitch) (type u8 layout level))
  (if (and (= layout (gfx-code texture-layout linear)) (/= pitch 0))
      pitch
      (* (rsx-level-blocks code width level) (rsx-format-bytes code))))

(defun rsx-texture-level-bytes (code layout width height depth pitch border level)
  "the guest bytes of LEVEL of one face"
  (declare (type u32 code width height depth pitch) (type u8 layout border level))
  (let ((b (if (= layout (gfx-code texture-layout linear)) border 0)))
    (* (rsx-texture-row-bytes code layout (+ width (* 2 b)) pitch level)
       (+ (rsx-level-blocks code height level) (* 2 b))
       (rsx-level-extent depth level))))

(defun rsx-texture-face-bytes (code layout width height depth pitch border levels)
  "the guest bytes from one cube face to the next"
  (declare (type u32 code width height depth pitch) (type u8 layout border levels))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (l levels)
      (setq n (+ n (rsx-texture-level-bytes code layout width height depth pitch border l))))
    (if (or (= layout (gfx-code texture-layout morton)) (and (= pitch 0) (= (rsx-format-block-side code) 4)))
        (logand (+ n 127) (lognot 127))
        n)))

(defun rsx-texture-level-offset (code layout width height depth pitch border level)
  "where LEVEL starts in a face"
  (declare (type u32 code width height depth pitch) (type u8 layout border level))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (l level n)
      (setq n (+ n (rsx-texture-level-bytes code layout width height depth pitch border l))))))

(defun rsx-texel-offset (code layout width height depth pitch border level x y z)
  "where block (X, Y) of slice Z lies in LEVEL (from the level's start)"
  (declare (type u32 code width height depth pitch x y z) (type u8 layout border level))
  (let ((bytes (rsx-format-bytes code)))
    (if (= layout (gfx-code texture-layout linear))
        (let ((row (rsx-texture-row-bytes code layout (+ width (* 2 border)) pitch level)))
          (+ (* (+ (* z (+ (rsx-level-blocks code height level) (* 2 border))) y border) row)
             (* (+ x border) bytes)))
        (let ((lw (integer-length (- (rsx-level-blocks code width level) 1)))
              (lh (integer-length (- (rsx-level-blocks code height level) 1))))
          (* bytes (texfmt-morton-3d x y z lw lh (integer-length (- (rsx-level-extent depth level) 1))))))))
