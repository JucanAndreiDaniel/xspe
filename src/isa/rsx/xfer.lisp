;;;; xfer.lisp - the transfer classes: NV0039 (memory to memory), NV3062/NV309E (2D surfaces),
;;;; NV308A (image from the CPU), NV3089 (scaled image from memory). Scaffold.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; These change guest memory, not the graphics state: they are DMA and
;;;; blit engines. NV0039 copies lines; NV308A writes the words of its COLOR
;;;; methods into the NV3062 destination surface. NV3089 (scaled,
;;;; format-converting blits) is registers only for now: TODO. Each finished
;;;; transfer counts in RSX-TRANSFERS. A Vulkan translation would match these
;;;; against vkCmdCopyBuffer / vkCmdBlitImage on cached surfaces (TODO).

(in-package :isa.rsx)

;;; ---- NV0039: memory to memory ----------------------------------------------------------------------

(define-rsx-registers
  (NV0039_SET_OBJECT #x2000) (NV0039_SET_CONTEXT_DMA_NOTIFIES #x2180)
  (NV0039_SET_CONTEXT_DMA_BUFFER_IN #x2184) (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #x2188)
  (NV0039_OFFSET_IN #x230C) (NV0039_OFFSET_OUT #x2310)
  (NV0039_PITCH_IN #x2314 "signed") (NV0039_PITCH_OUT #x2318 "signed")
  (NV0039_LINE_LENGTH_IN #x231C "bytes") (NV0039_LINE_COUNT #x2320)
  (NV0039_FORMAT #x2324 "input stride 0..7, output stride 8..15 (bytes between elements)"))

(defmethod-rsx NV0039_BUFFER_NOTIFY #x2328 (value)
  "copy LINE_COUNT lines of LINE_LENGTH_IN bytes (TODO: element strides other than 1)"
  (let ((in (rsx-address rsx (mreg NV0039_SET_CONTEXT_DMA_BUFFER_IN) (mreg NV0039_OFFSET_IN)))
        (out (rsx-address rsx (mreg NV0039_SET_CONTEXT_DMA_BUFFER_OUT) (mreg NV0039_OFFSET_OUT)))
        (pitch-in (sext 32 (mreg NV0039_PITCH_IN)))
        (pitch-out (sext 32 (mreg NV0039_PITCH_OUT)))
        (length (mreg NV0039_LINE_LENGTH_IN)))
    (dotimes (line (mreg NV0039_LINE_COUNT))
      (let ((src (wrap 32 (+ in (* line pitch-in)))) (dst (wrap 32 (+ out (* line pitch-out)))))
        (rsx-display-wrote rsx dst length)
        (dotimes (b length)
          (mem-write 8 (+ dst b) (mem-read 8 (+ src b))))))
    (setf (rsx-transfers rsx) (wrap 32 (+ (rsx-transfers rsx) 1)))))

;;; ---- NV3062 / NV309E: the 2D surfaces the image classes write ----------------------------------------

(define-rsx-registers
  (NV3062_SET_OBJECT #x6000) (NV3062_SET_CONTEXT_DMA_NOTIFIES #x6180)
  (NV3062_SET_CONTEXT_DMA_IMAGE_SOURCE #x6184) (NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN #x6188)
  (NV3062_SET_COLOR_FORMAT #x6300 "4 R5G6B5, 10 A8R8G8B8, 11 Y32")
  (NV3062_SET_PITCH #x6304 "source 0..15, destination 16..31")
  (NV3062_SET_OFFSET_SOURCE #x6308) (NV3062_SET_OFFSET_DESTIN #x630C)
  (NV309E_SET_OBJECT #x8000) (NV309E_SET_CONTEXT_DMA_NOTIFIES #x8180)
  (NV309E_SET_CONTEXT_DMA_IMAGE #x8184) (NV309E_SET_FORMAT #x8300) (NV309E_SET_OFFSET #x8304))

;;; ---- NV308A: image from the CPU ----------------------------------------------------------------------

(define-rsx-registers
  (NV308A_SET_OBJECT #xA000) (NV308A_SET_CONTEXT_DMA_NOTIFIES #xA180)
  (NV308A_SET_CONTEXT_COLOR_KEY #xA184) (NV308A_SET_CONTEXT_CLIP_RECTANGLE #xA188)
  (NV308A_SET_CONTEXT_PATTERN #xA18C) (NV308A_SET_CONTEXT_ROP #xA190)
  (NV308A_SET_CONTEXT_BETA1 #xA194) (NV308A_SET_CONTEXT_BETA4 #xA198)
  (NV308A_SET_CONTEXT_SURFACE #xA19C "TODO: NV309E (swizzled) destinations")
  (NV308A_SET_COLOR_CONVERSION #xA2F8) (NV308A_SET_OPERATION #xA2FC) (NV308A_SET_COLOR_FORMAT #xA300)
  (NV308A_POINT #xA304 "x 0..15, y 16..31") (NV308A_SIZE_OUT #xA308) (NV308A_SIZE_IN #xA30C))

(defmethod-rsx NV308A_COLOR (#xA400 #x700 4) (value i)
  "word I of the image's row at POINT, into the NV3062 destination (TODO: clipping, conversions)"
  (let* ((point (mreg NV308A_POINT))
         (bpp (if (= (mreg NV3062_SET_COLOR_FORMAT) 4) 2 4))
         (base (rsx-address rsx (mreg NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN) (mreg NV3062_SET_OFFSET_DESTIN)))
         (row (wrap 32 (+ base (* (ldb (byte 16 16) point) (ldb (byte 16 16) (mreg NV3062_SET_PITCH))))))
         (at (wrap 32 (+ row (* (ldb (byte 16 0) point) bpp) (* 4 i)))))
    (when (= i 0) (setf (rsx-blits rsx) (wrap 32 (+ (rsx-blits rsx) 1))))
    (rsx-display-wrote rsx at 4)
    (mem-write 32 at value)))

;;; ---- NV3089: scaled image from memory ------------------------------------------------------------------

(define-rsx-registers
  (NV3089_SET_OBJECT #xC000) (NV3089_SET_CONTEXT_DMA_NOTIFIES #xC180)
  (NV3089_SET_CONTEXT_DMA_IMAGE #xC184) (NV3089_SET_CONTEXT_PATTERN #xC188)
  (NV3089_SET_CONTEXT_ROP #xC18C) (NV3089_SET_CONTEXT_BETA1 #xC190) (NV3089_SET_CONTEXT_BETA4 #xC194)
  (NV3089_SET_CONTEXT_SURFACE #xC198) (NV3089_SET_COLOR_CONVERSION #xC2FC)
  (NV3089_SET_COLOR_FORMAT #xC300) (NV3089_SET_OPERATION #xC304)
  (NV3089_CLIP_POINT #xC308) (NV3089_CLIP_SIZE #xC30C)
  (NV3089_IMAGE_OUT_POINT #xC310) (NV3089_IMAGE_OUT_SIZE #xC314)
  (NV3089_DS_DX #xC318 "fixed point 12.20") (NV3089_DT_DY #xC31C "fixed point 12.20")
  (NV3089_IMAGE_IN_SIZE #xC400) (NV3089_IMAGE_IN_FORMAT #xC404 "pitch 0..15, origin, interpolator")
  (NV3089_IMAGE_IN_OFFSET #xC408))

(defmethod-rsx NV3089_IMAGE_IN #xC40C (value)
  "starts the scaled blit: TODO (sampling, format conversion, swizzled destinations)"
  (setf (rsx-blits rsx) (wrap 32 (+ (rsx-blits rsx) 1))))
