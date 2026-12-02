;; a viewport that is not [-1, 1] over the surface: scale (2, 2) and offset
;; 0, the positions in a 32 x 16 space, as a 2D library that draws in its
;; own coordinates sets it up. The RSX puts a position at position * scale +
;; offset and clips to the viewport clip, so a green quad from (4, 2) to
;; (12, 6) covers pixels 8..23 x 4..11 and a red one from (24, 10) to
;; (40, 20) runs past the 64 x 32 surface, cut at its corner. Clip-space
;; positions this far outside [-1, 1] must not be clipped away. Lowered with
;; the vulkan resolute (tests/present/gpu.cmake) it prints pixels of the
;; shown frame.

(in-package :rsxvk)

(defconstant +io+ #x10000000)           ; IO offset 0
(defconstant +control+ #x0FFFF000)
(defconstant +labels+ #x0FF00000)

;; (define-words name words-form): a typed u32 array computed at compile time
(defmacro define-words (name form)
  (let ((words (eval form)))
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,(length words))) ,name))
       (defparameter ,name (make-array ,(length words) :element-type '(unsigned-byte 32)
                                                       :initial-contents ',words)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vp-words ()
    (loop for i in (list (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 0 :isrc 0
                                               :src0 (isa.rsx::vp-src-bits :input 0))
                         (isa.rsx::vp-assemble :vec 'isa.rsx::vmov :vres t :dst 1 :isrc 3
                                               :src0 (isa.rsx::vp-src-bits :input 0) :end t))
          append (loop for k below 4 collect (ldb (byte 32 (* 32 (- 3 k))) i))))

  (defun fp-words ()
    (isa.rsx::fp-memory-words (list (isa.rsx::fp-assemble 'isa.rsx::mov :dst 0 :attr 1
                                                          :src0 (isa.rsx::fp-src-bits :input 0) :end t))))

  (defparameter *frame-source*
    `(;; colour A8R8G8B8 at local 0 (pitch 256), depth Z24S8 at local #x10000: 64 x 32
      (NV4097_SET_CONTEXT_DMA_COLOR_A #xFEED0000 #xFEED0000)
      (NV4097_SET_SURFACE_CLIP_HORIZONTAL ,(ash 64 16) ,(ash 32 16) #x148 256 0 #x10000)
      (NV4097_SET_SURFACE_PITCH_Z 256)
      (NV4097_SET_SURFACE_COLOR_TARGET 1)
      ;; the viewport clip is the surface; window = position * 2 (y down), depth 0..1
      (NV4097_SET_VIEWPORT_HORIZONTAL ,(ash 64 16) ,(ash 32 16))
      (NV4097_SET_VIEWPORT_OFFSET 0.0 0.0 0.5 0.0 2.0 2.0 0.5 0.0)
      (NV4097_SET_SCISSOR_HORIZONTAL ,(ash 64 16) ,(ash 32 16))
      ;; clear colour #x204080, depth 1, stencil 0
      (NV4097_SET_COLOR_CLEAR_VALUE #xFF204080)
      (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
      (NV4097_SET_CLEAR_RECT_HORIZONTAL ,(ash 64 16) ,(ash 32 16))
      (NV4097_CLEAR_SURFACE #xF3)
;; the programs: o[0] = v[0], o[1] = v[3]; R0 = COL0, in local memory at #x20000
      (NV4097_SET_TRANSFORM_PROGRAM_LOAD 0)
      (NV4097_SET_TRANSFORM_PROGRAM ,@(vp-words))
      (NV4097_SET_TRANSFORM_PROGRAM_START 0)
      (NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK 3)
      (NV4097_SET_SHADER_CONTROL #x40)
      (NV4097_SET_SHADER_PROGRAM #x20001)
      ;; arrays in main memory: 0 float4 positions (stride 16), 3 ubyte4 colours (stride 4)
      (NV4097_SET_VERTEX_DATA_ARRAY_OFFSET #x80100000 0 0 #x80100100)
      (NV4097_SET_VERTEX_DATA_ARRAY_FORMAT #x1042 0 0 #x0444)
      ;; the green quad, then the red one
      (NV4097_SET_BEGIN_END 8) (NV4097_DRAW_ARRAYS ,(ash 3 24)) (NV4097_SET_BEGIN_END 0)
      (NV4097_SET_BEGIN_END 8) (NV4097_DRAW_ARRAYS ,(logior 4 (ash 3 24))) (NV4097_SET_BEGIN_END 0)
      (GCM_FLIP_COMMAND 0)
      done
      (:jump done)))

  (defun vertex-words ()
    "positions (x y z w) of vertices 0..7, as big-endian float words"
    (mapcar #'f32-bits
            '(4.0 2.0 0.5 1.0   12.0 2.0 0.5 1.0   12.0 6.0 0.5 1.0   4.0 6.0 0.5 1.0
              24.0 10.0 0.5 1.0   40.0 10.0 0.5 1.0   40.0 20.0 0.5 1.0   24.0 20.0 0.5 1.0))))

(define-words *frame* (rsx-assemble #x1000 *frame-source*))
(define-words *positions* (vertex-words))
(define-words *fragment-program* (fp-words))
(define-words *colours* (list #x00FF00FF #x00FF00FF #x00FF00FF #x00FF00FF #xFF0000FF #xFF0000FF #xFF0000FF #xFF0000FF))
(defmacro frame-end () (cdr (assoc 'done (rsx-assemble-labels #x1000 *frame-source*))))

(declaim (type rsx *rsx*))
(defvar *rsx* (make-rsx))

(defun put-words (ea words n)
  (declare (type (unsigned-byte 32) ea n) (type (simple-array (unsigned-byte 32) (*)) words))
  (dotimes (i n) (mem-write 32 (+ ea (* 4 i)) (aref words i))))

(defun show (label x)
  (declare (type (unsigned-byte 32) x))
  (host-write-string label)
  (host-write-string " ")
  (host-write-hex x 8)
  (host-newline))

(defun count-line (label x)
  (declare (type (unsigned-byte 32) x))
  (host-write-string label)
  (host-write-string " ")
  (host-write-udec x)
  (host-newline))

(define-entry main "main" ()
  (let ((r *rsx*))
    (setf (rsx-io-base r) +io+ (rsx-io-size r) #x1000000 (rsx-control r) +control+ (rsx-label-base r) +labels+
          (aref (rsx-display-width r) 0) 64 (aref (rsx-display-height r) 0) 32 (rsx-display-count r) 1)
    (dotimes (i 32) (mem-write 32 (+ +io+ #x100000 (* 4 i)) (aref *positions* i)))
    (dotimes (i 8) (mem-write 32 (+ +io+ #x100100 (* 4 i)) (aref *colours* i)))
    (dotimes (i 4) (mem-write 32 (+ #xC0020000 (* 4 i)) (aref *fragment-program* i)))
    (dotimes (i (length *frame*)) (mem-write 32 (+ +io+ #x1000 (* 4 i)) (aref *frame* i)))
    (mem-write 32 (+ +control+ 4) #x1000)
    (mem-write 32 +control+ (frame-end))
    (if (/= (present-open 64 32 2) 0)
        (progn (host-write-string "SKIP: no Vulkan device") (host-newline))
        (let ((p *present*))
          (count-line "commands" (rsx-run r 1000))
          (count-line "status" (rsx-status r))
          (count-line "frames" (pr-frames p))
          (count-line "clears" (pr-clears p))
          (count-line "draws" (pr-draws p))
          (count-line "skipped" (pr-skipped p))
          (show "green (8,4)" (host-vkp-pixel 8 4))
          (show "green (16,8)" (host-vkp-pixel 16 8))
          (show "green (23,11)" (host-vkp-pixel 23 11))
          (show "clear (24,11)" (host-vkp-pixel 24 11))
          (show "clear (7,4)" (host-vkp-pixel 7 4))
          (show "clear (40,8)" (host-vkp-pixel 40 8))
          (show "red (48,20)" (host-vkp-pixel 48 20))
          (show "red (63,31)" (host-vkp-pixel 63 31))
          (show "clear (47,20)" (host-vkp-pixel 47 20))
          (host-vkp-dump "present.ppm")
          (present-close)))))
