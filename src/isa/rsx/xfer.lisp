;;;; xfer.lisp - the transfer classes: NV0039 (memory to memory), NV3062/NV309E (2D surfaces),
;;;; NV308A (image from the CPU), NV3089 (scaled image from memory).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; These change guest memory, not the graphics state: they are DMA and
;;;; blit engines. NV0039 copies lines (with element strides from FORMAT);
;;;; NV308A writes the words of its COLOR methods into the NV3062 (linear)
;;;; or NV309E (swizzled) destination surface; NV3089 performs scaled or
;;;; unscaled 2D blits into linear or swizzled destinations. Each finished
;;;; transfer counts in RSX-TRANSFERS / RSX-BLITS.

(in-package :isa.rsx)

(defun rsx-dma-notify (rsx dma)
  "write a 16-byte completion notification (status 0) to DMA object DMA when mapped"
  (declare (type rsx rsx) (type u32 dma))
  (unless (= dma 0)
    (let ((a (rsx-address rsx dma 0)))
      (unless (= a 0)
        (mem-write 64 a (rsx-commands rsx))
        (mem-write 32 (wrap 32 (+ a 8)) 0)
        (mem-write 32 (wrap 32 (+ a 12)) 0))))
  nil)

(defun rsx-xfer-rect-event (rsx kind address stride row-bytes rows)
  "emit transfer event KIND for 2D guest rectangle (ADDRESS, STRIDE, ROW-BYTES, ROWS)"
  (declare (type rsx rsx) (type u8 kind) (type u32 address stride row-bytes rows))
  (when (and (/= address 0) (> row-bytes 0) (> rows 0))
    (setf (rsx-sync-addr rsx) address (rsx-sync-stride rsx) stride
          (rsx-sync-row rsx) row-bytes (rsx-sync-rows rsx) rows)
    (rsx-event rsx kind))
  nil)

;;; ---- NV0039: memory to memory ----------------------------------------------------------------------

(define-rsx-registers
  (NV0039_SET_OBJECT #x2000) (NV0039_SET_CONTEXT_DMA_NOTIFIES #x2180)
  (NV0039_SET_CONTEXT_DMA_BUFFER_IN #x2184) (NV0039_SET_CONTEXT_DMA_BUFFER_OUT #x2188)
  (NV0039_OFFSET_IN #x230C) (NV0039_OFFSET_OUT #x2310)
  (NV0039_PITCH_IN #x2314 "signed") (NV0039_PITCH_OUT #x2318 "signed")
  (NV0039_LINE_LENGTH_IN #x231C "bytes") (NV0039_LINE_COUNT #x2320)
  (NV0039_FORMAT #x2324 "input stride 0..7, output stride 8..15 (bytes between elements)"))

(define-rsx-fields ((NV0039_FORMAT) (in-stride 0 8) (out-stride 8 8)))

(defmethod-rsx NV0039_SET_OBJECT #x2000 (value)
  "bind NV0039 memory-to-memory DMA object on its subchannel")

(defun rsx-copy-line (src dst length)
  "Copy a contiguous NV0039 line in forward byte order."
  (declare (type (unsigned-byte 32) src dst length))
  ;; A write less than a word ahead of the read can feed that same
  ;; word. In this case the whole line must advance one byte at a time.
  (let ((words (if (< (wrap 32 (- dst src)) 8) 0 (ash length -3))))
    (dotimes (i words)
      (mem-write 64 (wrap 32 (+ dst (* i 8))) (mem-read 64 (wrap 32 (+ src (* i 8))))))
    (dotimes (i (- length (* words 8)))
      (let ((b (+ (* words 8) i)))
        (mem-write 8 (wrap 32 (+ dst b)) (mem-read 8 (wrap 32 (+ src b))))))))

(defmethod-rsx NV0039_BUFFER_NOTIFY #x2328 (value)
  "copy LINE_COUNT lines of LINE_LENGTH_IN elements with FORMAT strides, writing the completion notifier"
  (declare (ignore value))
  (let* ((in (rsx-address rsx (mreg NV0039_SET_CONTEXT_DMA_BUFFER_IN) (mreg NV0039_OFFSET_IN)))
         (out (rsx-address rsx (mreg NV0039_SET_CONTEXT_DMA_BUFFER_OUT) (mreg NV0039_OFFSET_OUT)))
         (pitch-in (sext 32 (mreg NV0039_PITCH_IN)))
         (pitch-out (sext 32 (mreg NV0039_PITCH_OUT)))
         (length (mreg NV0039_LINE_LENGTH_IN))
         (fmt (mreg NV0039_FORMAT))
         (in-inc (max 1 (ldb (byte 8 0) fmt)))
         (out-inc (max 1 (ldb (byte 8 8) fmt)))
         (lcnt (mreg NV0039_LINE_COUNT))
         (src-row (wrap 32 (* length in-inc)))
         (dst-row (wrap 32 (* length out-inc)))
         (src-rows (if (and (> lcnt 0) (= pitch-in 0)) 1 lcnt))
         (dst-rows (if (and (> lcnt 0) (= pitch-out 0)) 1 lcnt))
         (src-stride (if (= pitch-in 0) src-row
                         (if (< pitch-in 0) (wrap 32 (- 0 pitch-in)) (wrap 32 pitch-in))))
         (dst-stride (if (= pitch-out 0) dst-row
                         (if (< pitch-out 0) (wrap 32 (- 0 pitch-out)) (wrap 32 pitch-out))))
         (src-lo (if (and (> lcnt 0) (< pitch-in 0))
                     (wrap 32 (- in (wrap 32 (* (- lcnt 1) src-stride))))
                     in))
         (dst-lo (if (and (> lcnt 0) (< pitch-out 0))
                     (wrap 32 (- out (wrap 32 (* (- lcnt 1) dst-stride))))
                     out))
         ;; An output step > 1 leaves bytes untouched between written elements, so even a whole-rect
         ;; overlap must write back before invalidation.
         (dst-pre-ev (if (> out-inc 1) +rsx-event-sync+ +rsx-event-prepare-write+)))
    (declare (type u32 lcnt src-row dst-row src-rows dst-rows src-stride dst-stride src-lo dst-lo)
             (type u8 dst-pre-ev))
    ;; flush dirty surfaces read by source, and flush partially-overlapped (or sparse) surfaces at destination
    ;; (wholly-overwritten dense surfaces need no write-back before being dropped)
    (rsx-xfer-rect-event rsx +rsx-event-sync+ src-lo src-stride src-row src-rows)
    (rsx-xfer-rect-event rsx dst-pre-ev dst-lo dst-stride dst-row dst-rows)
    (dotimes (line lcnt)
      (let ((src (wrap 32 (+ in (* line pitch-in)))) (dst (wrap 32 (+ out (* line pitch-out)))))
        (rsx-display-wrote rsx dst (* length out-inc))
        (if (and (= in-inc 1) (= out-inc 1))
            (rsx-copy-line src dst length)
            (dotimes (b length)
              (mem-write 8 (wrap 32 (+ dst (* b out-inc))) (mem-read 8 (wrap 32 (+ src (* b in-inc)))))))))
    (rsx-xfer-rect-event rsx +rsx-event-write+ dst-lo dst-stride dst-row dst-rows)
    ;; On NV04..NV47, NV0039_BUFFER_NOTIFY writes a 16-byte completion notifier even for value=0
    ;; (WRITE_ONLY; value=1 is WRITE_THEN_AWAKEN; [ENVYTOOLS] docs/hw/graph/intro.rst, nouveau_bo0039.c).
    (rsx-dma-notify rsx (mreg NV0039_SET_CONTEXT_DMA_NOTIFIES))
    (let ((lcnt64 lcnt) (len64 length))
      (declare (type u64 lcnt64 len64))
      (rsx-stream-note-xfer rsx in out (* lcnt64 len64)))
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

(defun rsx-2d-source-address (rsx)
  "guest address of the NV3062 2D source surface"
  (declare (type rsx rsx))
  (rsx-address rsx (mreg NV3062_SET_CONTEXT_DMA_IMAGE_SOURCE) (mreg NV3062_SET_OFFSET_SOURCE)))

(defun rsx-2d-notify (rsx swizzled)
  "notify completion on the active NV3062 or NV309E destination surface"
  (declare (type rsx rsx) (type u1 swizzled))
  (rsx-dma-notify rsx (if (= swizzled 1)
                          (mreg NV309E_SET_CONTEXT_DMA_NOTIFIES)
                          (mreg NV3062_SET_CONTEXT_DMA_NOTIFIES))))

(defun rsx-surface-is-swizzled-p (rsx surf)
  "true when surface handle SURF names the NV309E swizzled surface class"
  (declare (type rsx rsx) (type u32 surf))
  (or (= surf #x31337A73) (and (/= surf 0) (= surf (mreg NV309E_SET_OBJECT)))))

(defun rsx-swizzled-dest-address (rsx x y bpp)
  "guest address of pixel (X, Y) in the NV309E Morton-swizzled surface (0 if unmapped)"
  (declare (type rsx rsx) (type u32 x y bpp))
  (let ((base (rsx-address rsx (mreg NV309E_SET_CONTEXT_DMA_IMAGE) (mreg NV309E_SET_OFFSET))))
    (if (= base 0)
        0
        (let* ((fmt (mreg NV309E_SET_FORMAT))
               (lw (ldb (byte 8 16) fmt))
               (lh (ldb (byte 8 24) fmt)))
          (wrap 32 (+ base (* bpp (texfmt-morton-3d x y 0 lw lh 0))))))))

;;; ---- NV308A: image from the CPU ----------------------------------------------------------------------

(define-rsx-registers
  (NV308A_SET_OBJECT #xA000) (NV308A_SET_CONTEXT_DMA_NOTIFIES #xA180)
  (NV308A_SET_CONTEXT_COLOR_KEY #xA184) (NV308A_SET_CONTEXT_CLIP_RECTANGLE #xA188)
  (NV308A_SET_CONTEXT_PATTERN #xA18C) (NV308A_SET_CONTEXT_ROP #xA190)
  (NV308A_SET_CONTEXT_BETA1 #xA194) (NV308A_SET_CONTEXT_BETA4 #xA198)
  (NV308A_SET_CONTEXT_SURFACE #xA19C "NV3062 (linear) or NV309E (swizzled) destination")
  (NV308A_SET_COLOR_CONVERSION #xA2F8) (NV308A_SET_OPERATION #xA2FC) (NV308A_SET_COLOR_FORMAT #xA300)
  (NV308A_POINT #xA304 "x 0..15, y 16..31") (NV308A_SIZE_OUT #xA308) (NV308A_SIZE_IN #xA30C))

(defun rsx-308a-context-mask (rsx)
  "bitmask of configured NV308A auxiliary context handles (object, notifies, color-key, clip, pattern, rop, beta1/4)"
  (declare (type rsx rsx))
  (logior (b2i (/= (mreg NV308A_SET_OBJECT) 0))
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_DMA_NOTIFIES) 0)) 1)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_COLOR_KEY) 0)) 2)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_CLIP_RECTANGLE) 0)) 3)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_PATTERN) 0)) 4)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_ROP) 0)) 5)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_BETA1) 0)) 6)
          (ash (b2i (/= (mreg NV308A_SET_CONTEXT_BETA4) 0)) 7)))

(defmethod-rsx NV308A_COLOR (#xA400 #x700 4) (value i)
  "word I of the CPU image upload at POINT into the NV3062 (linear) or NV309E (swizzled) destination"
  (let* ((point (mreg NV308A_POINT))
         (px (ldb (byte 16 0) point)) (py (ldb (byte 16 16) point))
         (size-in (mreg NV308A_SIZE_IN)) (size-out (mreg NV308A_SIZE_OUT))
         (in-w (ldb (byte 16 0) size-in))
         (out-w (ldb (byte 16 0) size-out)) (out-h (ldb (byte 16 16) size-out))
         (surf (mreg NV308A_SET_CONTEXT_SURFACE))
         (swz (rsx-surface-is-swizzled-p rsx surf))
         (sfmt (mreg NV308A_SET_COLOR_FORMAT))
         (dfmt (if swz (ldb (byte 16 0) (mreg NV309E_SET_FORMAT)) (mreg NV3062_SET_COLOR_FORMAT)))
         (bpp (if (or (= dfmt 4) (= sfmt 2) (= sfmt 7)) 2 4))
         (op (mreg NV308A_SET_OPERATION))
         (conv (mreg NV308A_SET_COLOR_CONVERSION))
         (skip (and (= op 1) (= value 0))))
    (declare (ignorable conv))
    (when (= i 0)
      (setf (rsx-blits rsx) (wrap 32 (+ (rsx-blits rsx) 1)))
      (let ((dst-lo 0) (dst-stride 0) (dst-row 0) (dst-rows 0))
        (declare (type u32 dst-lo dst-stride dst-row dst-rows))
        (if swz
            (let* ((base (rsx-address rsx (mreg NV309E_SET_CONTEXT_DMA_IMAGE) (mreg NV309E_SET_OFFSET)))
                   (fmt (mreg NV309E_SET_FORMAT))
                   (shift (min 24 (+ (ldb (byte 8 16) fmt) (ldb (byte 8 24) fmt))))
                   (span (max 4 (wrap 32 (* bpp (ash 1 shift))))))
              (declare (type u32 base fmt shift span))
              (setq dst-lo base dst-stride span dst-row span dst-rows 1))
            (let* ((base (rsx-address rsx (mreg NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN) (mreg NV3062_SET_OFFSET_DESTIN)))
                   (pitch (ldb (byte 16 16) (mreg NV3062_SET_PITCH)))
                   (rows (max 1 out-h))
                   (row-b (max 4 (* (max 1 out-w) bpp))))
              (declare (type u32 base pitch rows row-b))
              (setq dst-lo (wrap 32 (+ base (* py pitch) (* px bpp)))
                    dst-stride (if (> pitch 0) pitch row-b)
                    dst-row row-b
                    dst-rows rows)))
        ;; Operation 1 skips zero words and swizzled uploads may touch only part of the Morton span,
        ;; so write back every overlapping surface before dropping it.
        (let ((pre-ev (if (or (= op 1) swz) +rsx-event-sync+ +rsx-event-prepare-write+)))
          (declare (type u8 pre-ev))
          (rsx-xfer-rect-event rsx pre-ev dst-lo dst-stride dst-row dst-rows))
        (rsx-xfer-rect-event rsx +rsx-event-write+ dst-lo dst-stride dst-row dst-rows)))
    (unless skip
      (let* ((row-words (if (and (> in-w 0) (> bpp 0)) (max 1 (ash (* in-w bpp) -2)) 0))
             (wy (if (> row-words 0) (floor i row-words) 0))
             (wx-word (if (> row-words 0) (mod i row-words) i))
             (clipped (and (> out-w 0) (> out-h 0)
                           (or (>= wy out-h) (>= (ash (* wx-word 4) (if (= bpp 2) -1 -2)) out-w)))))
        (unless clipped
          (if swz
              (let ((x0 (+ px (if (= bpp 2) (* wx-word 2) wx-word))) (y0 (+ py wy)))
                (if (= bpp 4)
                    (let ((at (rsx-swizzled-dest-address rsx x0 y0 4)))
                      (unless (= at 0) (rsx-display-wrote rsx at 4) (mem-write 32 at value)))
                    (let ((a0 (rsx-swizzled-dest-address rsx x0 y0 2))
                          (a1 (rsx-swizzled-dest-address rsx (+ x0 1) y0 2)))
                      (unless (= a0 0) (rsx-display-wrote rsx a0 2) (mem-write 16 a0 (ldb (byte 16 0) value)))
                      (unless (= a1 0) (rsx-display-wrote rsx a1 2) (mem-write 16 a1 (ldb (byte 16 16) value))))))
              (let* ((base (rsx-address rsx (mreg NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN) (mreg NV3062_SET_OFFSET_DESTIN)))
                     (pitch (ldb (byte 16 16) (mreg NV3062_SET_PITCH)))
                     (row (wrap 32 (+ base (* (+ py wy) pitch))))
                     (at (wrap 32 (+ row (* px bpp) (* 4 wx-word)))))
                (rsx-display-wrote rsx at 4)
                (mem-write 32 at value))))))))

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

(defun rsx-3089-context-mask (rsx)
  "bitmask of configured NV3089 auxiliary context handles (object, notifies, pattern, rop, beta1/4)"
  (declare (type rsx rsx))
  (logior (b2i (/= (mreg NV3089_SET_OBJECT) 0))
          (ash (b2i (/= (mreg NV3089_SET_CONTEXT_DMA_NOTIFIES) 0)) 1)
          (ash (b2i (/= (mreg NV3089_SET_CONTEXT_PATTERN) 0)) 2)
          (ash (b2i (/= (mreg NV3089_SET_CONTEXT_ROP) 0)) 3)
          (ash (b2i (/= (mreg NV3089_SET_CONTEXT_BETA1) 0)) 4)
          (ash (b2i (/= (mreg NV3089_SET_CONTEXT_BETA4) 0)) 5)))

(defmethod-rsx NV3089_IMAGE_IN #xC40C (value)
  "scaled/unscaled 2D blit from memory to NV3062 (linear) or NV309E (swizzled) destination"
  (let* ((surf (mreg NV3089_SET_CONTEXT_SURFACE))
         (is-2d (or (= surf #x313371C3) (and (/= surf 0) (= surf (mreg NV3062_SET_OBJECT)))))
         (is-swz (rsx-surface-is-swizzled-p rsx surf))
         (src (rsx-address rsx (mreg NV3089_SET_CONTEXT_DMA_IMAGE) (mreg NV3089_IMAGE_IN_OFFSET)))
         (dst (if is-swz
                  (rsx-address rsx (mreg NV309E_SET_CONTEXT_DMA_IMAGE) (mreg NV309E_SET_OFFSET))
                  (rsx-address rsx (mreg NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN) (mreg NV3062_SET_OFFSET_DESTIN))))
         (in-sz (mreg NV3089_IMAGE_IN_SIZE))
         (out-sz (mreg NV3089_IMAGE_OUT_SIZE))
         (out-pt (mreg NV3089_IMAGE_OUT_POINT))
         (clip-pt (mreg NV3089_CLIP_POINT))
         (clip-sz (mreg NV3089_CLIP_SIZE))
         (in-w (ldb (byte 16 0) in-sz)) (in-h (ldb (byte 16 16) in-sz))
         (out-w (ldb (byte 16 0) out-sz)) (out-h (ldb (byte 16 16) out-sz))
         (out-x (ldb (byte 16 0) out-pt)) (out-y (ldb (byte 16 16) out-pt))
         (clip-x (ldb (byte 16 0) clip-pt)) (clip-y (ldb (byte 16 16) clip-pt))
         (clip-w (ldb (byte 16 0) clip-sz)) (clip-h (ldb (byte 16 16) clip-sz))
         (in-x (ash (ldb (byte 16 0) value) -4)) (in-y (ash (ldb (byte 16 16) value) -4))
         (in-pitch (ldb (byte 16 0) (mreg NV3089_IMAGE_IN_FORMAT)))
         (out-pitch (ldb (byte 16 16) (mreg NV3062_SET_PITCH)))
         (sfmt (mreg NV3089_SET_COLOR_FORMAT))
         (dfmt (if is-swz (ldb (byte 16 0) (mreg NV309E_SET_FORMAT)) (mreg NV3062_SET_COLOR_FORMAT)))
         (sbpp (if (or (= sfmt 2) (= sfmt 7)) 2 4))
         (dbpp (if (= dfmt 4) 2 4))
         (op (mreg NV3089_SET_OPERATION))
         (conv (mreg NV3089_SET_COLOR_CONVERSION))
         (ds-dx (mreg NV3089_DS_DX)) (dt-dy (mreg NV3089_DT_DY)))
    (declare (ignorable conv))
    (when (and (or is-2d is-swz) (/= src 0) (/= dst 0) (> out-w 0) (> out-h 0) (> in-w 0) (> in-h 0) (= sbpp dbpp))
      (let* ((x0 (if (> clip-w 0) (max out-x clip-x) out-x))
             (y0 (if (> clip-h 0) (max out-y clip-y) out-y))
             (x1 (if (> clip-w 0) (min (+ out-x out-w) (+ clip-x clip-w)) (+ out-x out-w)))
             (y1 (if (> clip-h 0) (min (+ out-y out-h) (+ clip-y clip-h)) (+ out-y out-h)))
             (w-clip (if (> x1 x0) (- x1 x0) 0))
             (h-clip (if (> y1 y0) (- y1 y0) 0))
             (dx0 (- x0 out-x))
             (dy0 (- y0 out-y)))
        (when (and (> w-clip 0) (> h-clip 0))
          (let* ((s-stride (if (> in-pitch 0) in-pitch (* in-w sbpp)))
                 (d-stride (if (> out-pitch 0) out-pitch (* out-w dbpp)))
                 (src-row (* in-w sbpp))
                 (dst-lo (if is-swz dst (wrap 32 (+ dst (* y0 d-stride) (* x0 dbpp)))))
                 (dst-stride (if is-swz
                                 (let* ((fmt (mreg NV309E_SET_FORMAT))
                                        (shift (min 24 (+ (ldb (byte 8 16) fmt) (ldb (byte 8 24) fmt)))))
                                   (declare (type u32 fmt shift))
                                   (max 4 (wrap 32 (* dbpp (ash 1 shift)))))
                                 d-stride))
                 (dst-row (if is-swz dst-stride (* w-clip dbpp)))
                 (dst-rows (if is-swz 1 h-clip))
                 (swz-whole (and is-swz
                                 (= x0 0) (= y0 0)
                                 (let* ((fmt (mreg NV309E_SET_FORMAT))
                                        (sw (ash 1 (min 12 (ldb (byte 8 16) fmt))))
                                        (sh (ash 1 (min 12 (ldb (byte 8 24) fmt)))))
                                   (declare (type u32 fmt sw sh))
                                   (and (>= w-clip sw) (>= h-clip sh)))))
                 ;; Operation 1 skips zero source pixels and a partial swizzled blit leaves Morton
                 ;; pixels untouched, so write back every overlapping surface before dropping it.
                 (dst-pre-ev (if (or (= op 1) (and is-swz (not swz-whole)))
                                 +rsx-event-sync+ +rsx-event-prepare-write+)))
            (declare (type u32 s-stride d-stride src-row dst-lo dst-stride dst-row dst-rows)
                     (type u8 dst-pre-ev))
            (rsx-xfer-rect-event rsx +rsx-event-sync+ src s-stride src-row in-h)
            (rsx-xfer-rect-event rsx dst-pre-ev dst-lo dst-stride dst-row dst-rows)
            (cond
              (is-swz
               (dotimes (y h-clip)
                 (let* ((sy (min (- in-h 1) (+ in-y (ash (* (+ dy0 y) dt-dy) -20))))
                        (srow (wrap 32 (+ src (* sy s-stride)))))
                   (dotimes (x w-clip)
                     (let* ((sx (min (- in-w 1) (+ in-x (ash (* (+ dx0 x) ds-dx) -20))))
                            (px (if (= sbpp 4)
                                    (mem-read 32 (wrap 32 (+ srow (* 4 sx))))
                                    (mem-read 16 (wrap 32 (+ srow (* 2 sx)))))))
                       (unless (and (= op 1) (= px 0))
                         (let ((da (rsx-swizzled-dest-address rsx (+ x0 x) (+ y0 y) dbpp)))
                           (unless (= da 0)
                             (rsx-display-wrote rsx da dbpp)
                             (if (= sbpp 4) (mem-write 32 da px) (mem-write 16 da px))))))))))
              ((and (= op 3) (= ds-dx #x100000) (= dt-dy #x100000))
               (let ((row-bytes (* w-clip sbpp)))
                 (dotimes (y h-clip)
                   (let ((sa (wrap 32 (+ src (* (+ in-y dy0 y) s-stride) (* (+ in-x dx0) sbpp))))
                         (da (wrap 32 (+ dst (* (+ y0 y) d-stride) (* x0 dbpp)))))
                     (rsx-display-wrote rsx da row-bytes)
                     (if (and (= (logand sa 3) 0) (= (logand da 3) 0) (= (logand row-bytes 3) 0))
                         (dotimes (w (ash row-bytes -2))
                           (mem-write 32 (wrap 32 (+ da (* 4 w))) (mem-read 32 (wrap 32 (+ sa (* 4 w))))))
                         (dotimes (b row-bytes)
                           (mem-write 8 (wrap 32 (+ da b)) (mem-read 8 (wrap 32 (+ sa b))))))))))
              ((and (/= op 1) (= ds-dx #x100000) (= dt-dy #x100000))
               (let ((row-bytes (* w-clip sbpp)))
                 (dotimes (y h-clip)
                   (let ((sa (wrap 32 (+ src (* (+ in-y dy0 y) s-stride) (* (+ in-x dx0) sbpp))))
                         (da (wrap 32 (+ dst (* (+ y0 y) d-stride) (* x0 dbpp)))))
                     (rsx-display-wrote rsx da row-bytes)
                     (if (and (= (logand sa 3) 0) (= (logand da 3) 0) (= (logand row-bytes 3) 0))
                         (dotimes (w (ash row-bytes -2))
                           (mem-write 32 (wrap 32 (+ da (* 4 w))) (mem-read 32 (wrap 32 (+ sa (* 4 w))))))
                         (dotimes (b row-bytes)
                           (mem-write 8 (wrap 32 (+ da b)) (mem-read 8 (wrap 32 (+ sa b))))))))))
              (t
               (dotimes (y h-clip)
                 (let* ((sy (min (- in-h 1) (+ in-y (ash (* (+ dy0 y) dt-dy) -20))))
                        (srow (wrap 32 (+ src (* sy s-stride))))
                        (drow (wrap 32 (+ dst (* (+ y0 y) d-stride) (* x0 dbpp)))))
                   (rsx-display-wrote rsx drow (* w-clip dbpp))
                   (dotimes (x w-clip)
                     (let* ((sx (min (- in-w 1) (+ in-x (ash (* (+ dx0 x) ds-dx) -20))))
                            (px (if (= sbpp 4)
                                    (mem-read 32 (wrap 32 (+ srow (* 4 sx))))
                                    (mem-read 16 (wrap 32 (+ srow (* 2 sx)))))))
                       (unless (and (= op 1) (= px 0))
                         (if (= sbpp 4)
                             (mem-write 32 (wrap 32 (+ drow (* 4 x))) px)
                             (mem-write 16 (wrap 32 (+ drow (* 2 x))) px)))))))))
            (rsx-xfer-rect-event rsx +rsx-event-write+ dst-lo dst-stride dst-row dst-rows))
          (rsx-stream-note-blit rsx src dst w-clip h-clip sbpp (if is-swz 1 0))))))
  (setf (rsx-blits rsx) (wrap 32 (+ (rsx-blits rsx) 1))))
