;;;; gsshader.lisp - the PS2 GS shaders derived from src/isa/gs DEFINSNs into core:grv graphs (shared by every host).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Primitive drawing comes from GS-ROW and GS-PIXEL (GS-BATCH, src/present/pixelbatch.lisp); transfers,
;;;; display-circuit picture, CLUT loads, and page snapshot copies come from GS-AUX (src/isa/gs/gsaux.lisp)
;;;; via CORE::GS-GS-AUX-NODES. Every GPU backend (Vulkan/SPIR-V, amdgpu/RDNA, Adreno, i915, Metal, swgrv)
;;;; compiles the same core:grv graphs. The queue that dispatches them loads after this file (gsqueue.lisp).

(defpackage :gsvk
  (:use :cl :core :isa.gs :present)
  (:export #:gsvk-open #:gsvk-open-p #:gsvk-upload-pages #:gsvk-draw #:gsvk-pages-of #:gsvk-drawn #:gsvk-declined
           #:gsvk-page-mark #:gsvk-pages-clear
           #:gsvk-declined-sampling #:gsvk-declined-targets #:gsvk-pages-needed #:gsvk-bands #:gsvk-paged #:gsvk-copied
           #:gsvk-near-p #:gsvk-near-kind-p #:gsvk-page-kind
           #:gsvk-drawn-x0 #:gsvk-drawn-y0 #:gsvk-drawn-x1 #:gsvk-drawn-y1 #:gsvk-drawn-fbp #:gsvk-drawn-fbw
           #:gsvk-drawn-fpsm #:gsvk-drawn-zbp #:gsvk-drawn-zpsm #:gsvk-drawn-z #:gsvk-xfer-begin #:gsvk-xfer-word #:gsvk-xfer-flush
           #:gsvk-xfer-active-p #:gsvk-xfer-pages #:gsvk-picture #:gsvk-picture-hash #:gsvk-picture-hash-later #:gsvk-hashes #:gsvk-hash-take
           #:gsvk-hashes-settle #:gsvk-read #:gsvk-read-older-pages #:gsvk-word #:gsvk-get-span
           #:gsvk-dispatches #:gsvk-clut-load #:gsvk-clut-loads #:gsvk-clut-read #:gsvk-clut-put
           #:gsvk-uploaded-pages #:gsvk-xfer-pixels #:gsvk-xfer-declined #:gsvk-flush #:gsvk-batches #:gsvk-batched
           #:gsvk-batch-why #:gsvk-xfer-dispatches #:gsvk-xfer-chunks
           #:gsvk-xfer-why
           #:gsvk-xfer-shader #:gsvk-picture-shader #:gsvk-clut-shader #:gsvk-copy-shader
           #:gs-batch-shader #:gs-batch-walk-shader #:gs-batch-match #:gs-batch-record #:*gs-batch-state* #:+gs-batch-state-words+
           #:gs-psm-kind #:gs-psm-z #:gs-psm-s #:gs-psm-shift #:gs-psm-mask
           #:+gx-rec-words+ #:+gx-row+ #:+gx-n+ #:+gx-row0+ #:+clut-row+ #:+clut-rows+
           #:+snap-row+ #:+psm-none+))

(in-package :gsvk)

;;; ---- the shaders' parameters (words of a block; :W and :H are raster.lisp's, set by its dispatch) ----

;; transfer shader: upload chunk offsets for words, chunk records, and row-to-record table
(define-sx-params (96 :gx-words) :gx-recs :gx-rows)
;; picture shader: raw GS privileged registers PMODE, DISPFB1, DISPFB2, and interlaced field/halves
(define-sx-params (96 :gp-pmode) :gp-fb1-lo :gp-fb1-hi :gp-fb2-lo :gp-fb2-hi :gp-field :gp-halves)
;; page snapshot copy: first VRAM row and destination row offset (+SNAP-ROW+)
(define-sx-params (96 :gk-row) :gk-to)
;; CLUT load: CSM, GS entry format PSM, base block, width, CSM2 corner, 16-entry flag, base index, dest & prev CLUT rows
(define-sx-params (96 :gc-csm) :gc-psm :gc-bp :gc-bw :gc-x :gc-y :gc-four :gc-base :gc-row :gc-prev)

;;; ---- CPU-side PSM metadata (for page conflict bitmasks in gsqueue.lisp) ------------------------------

(defun gs-psm-kind (psm)
  "the layout format PSM's word is found by: 0 32-bit, 1 16-bit, 2 8-bit, 3 4-bit"
  (declare (type u8 psm))
  (case psm ((#x02 #x0A #x32 #x3A) 1) (#x13 2) (#x14 3) (t 0)))

;; A PSM the GS does not name (FRAME's six bits, ZBUF's four past #x30, TEX0's, BITBLTBUF's): the reference
;; reads and writes its pixels as PSMCT32 words, and holds such a depth to 16 bits.
(defconstant +psm-none+ #x3F)

(defun gs-psm-z (psm)
  "1 for the Z formats' layout (their blocks in another order)"
  (declare (type u8 psm))
  (case psm ((#x30 #x31 #x32 #x3A) 1) (t 0)))

(defun gs-psm-s (psm) (declare (type u8 psm)) (if (or (= psm #x0A) (= psm #x3A)) 1 0))

(defun gs-psm-shift (psm)
  "where a pixel of PSM starts in its word, for the 32-bit layout's formats"
  (declare (type u8 psm))
  (case psm ((#x1B #x24) 24) (#x2C 28) (t 0)))

(defun gs-psm-mask (psm)
  "the mask of a pixel of PSM, at bit 0"
  (declare (type u8 psm))
  (case psm ((#x01 #x31) #xFFFFFF) ((#x02 #x0A #x32 #x3A) #xFFFF) ((#x13 #x1B) #xFF) ((#x14 #x24 #x2C) #xF)
    (t #xFFFFFFFF)))

;;; ---- auxiliary shaders derived from GS-AUX DEFINSNs (src/isa/gs/gsaux.lisp) ----------------------------

(defmacro define-gs-aux-nodes ()
  (let ((n (length (third (assoc 'core::gs-gs-aux-nodes core::*pixel-programs*)))))
    `(progn
       (declaim (type (simple-array u32 (,n)) *gs-aux-nodes*))
       (defvar *gs-aux-nodes* (make-array ,n :element-type 'u32 :initial-element 0)))))
(define-gs-aux-nodes)

(defmacro gs-aux-reg! (file val)
  `(setf (aref *gs-aux-nodes* (pixel-register core::gs-gs-aux-nodes ,file)) ,val))

(defmacro gs-aux-reg (file &optional num)
  `(aref *gs-aux-nodes* (pixel-register core::gs-gs-aux-nodes ,file ,@(when num (list num)))))

(defmacro gs-aux-op (name)
  (third (or (find name (fourth (cdr (assoc 'core::gs-gs-aux-nodes core::*pixel-programs*)))
                   :key #'first :test #'core::same-name-p)
             (error "gs-aux-op: unknown instruction ~S" name))))

(defmacro gs-aux-mem (file)
  (or (position file (third (cdr (assoc 'core::gs-gs-aux-nodes core::*pixel-programs*)))
                :test #'core::same-name-p)
      (error "gs-aux-mem: unknown memory ~S" file)))

(defmacro gs-aux-step (name &optional w0 w1)
  (if w0
      `(progn
         (setq core:*pixel-word-n* 3)
         (setf (aref core:*pixel-word-nodes* 0) ,w0
               (aref core:*pixel-word-nodes* 1) ,(or w1 '(sx-const 0))
               (aref core:*pixel-word-nodes* 2) (sx-const 0))
         (core::gs-gs-aux-nodes (gs-aux-op ,name) *gs-aux-nodes*)
         (setq core:*pixel-word-n* 0))
      `(progn
         (setq core:*pixel-word-n* 0)
         (core::gs-gs-aux-nodes (gs-aux-op ,name) *gs-aux-nodes*))))

(defun gs-aux-clear ()
  (let ((zero (sx-const 0)))
    (declare (type u32 zero))
    (dotimes (i (pixel-registers core::gs-gs-aux-nodes))
      (setf (aref *gs-aux-nodes* i) zero)))
  (pixel-card-reset)
  nil)

(defconstant +gx-rec-words+ 12)  ; a chunk's record: psm, bits, bp, bw, dx, dy, rw, p0, sbit, word0, n, row0
(defconstant +gx-row+ 64)        ; invocations a row
(defconstant +gx-n+ 10) (defconstant +gx-row0+ 11)

(defun gsvk-xfer-shader ()
  "Host-to-local transfer shader derived from GS-AUX:XFER-PIXEL (atomic AND/OR bitfield merge into VRAM)."
  (sx-begin)
  (gs-aux-clear)
  (let* ((gx (sx-gid 0)) (gy (sx-gid 1))
         (row (sx (min gy (- (param :h) 1))))
         (rec (sx (+ (param :gx-recs) (* (up (+ (param :gx-rows) row)) (sx-const +gx-rec-words+)))))
         (k (sx (+ (* (- gy (up (+ rec (sx-const +gx-row0+)))) (sx-const +gx-row+)) gx)))
         (bits (sx (up (+ rec 1))))
         (pos (sx (+ (up (+ rec 8)) (* k bits))))
         (wi (sx (+ (param :gx-words) (up (+ rec 9)) (lsr pos 5)))))
    (gs-aux-reg! aux-psm (sx (up rec)))
    (gs-aux-reg! aux-bp (sx (up (+ rec 2))))
    (gs-aux-reg! aux-bw (sx (up (+ rec 3))))
    (gs-aux-reg! aux-dx (sx (up (+ rec 4))))
    (gs-aux-reg! aux-dy (sx (up (+ rec 5))))
    (gs-aux-reg! aux-rw (sx (up (+ rec 6))))
    (gs-aux-reg! aux-i (sx (+ (up (+ rec 7)) k)))
    (gs-aux-reg! aux-w0 (sx (up wi)))
    (gs-aux-reg! aux-w1 (sx (up (+ wi 1))))
    (gs-aux-reg! aux-sh (sx (logand pos 31)))
    (gs-aux-reg! keep (sx (if (and (< gx (sx-const +gx-row+)) (< gy (param :h))
                                   (< k (up (+ rec (sx-const +gx-n+)))))
                              1 0)))
    (pixel-card-memory (gs-aux-mem vram) 10 0)
    (setq core:*pixel-merge* 1)
    (gs-aux-step xfer-pixel)
    (pixel-card-stores 1)
    (setq core:*pixel-merge* 0))
  (sx-end))

(defun gsvk-picture-shader ()
  "Display-circuit picture shader derived from GS-AUX:PIC-ROW, PIC-C1, PIC-C2, PIC-MERGE (DISPFB1/2 + PMODE)."
  (sx-begin)
  (gs-aux-clear)
  (let ((x (sx-gid 0)) (y (sx-gid 1)))
    (gs-aux-reg! x x)
    (gs-aux-reg! y y)
    (gs-aux-reg! aux-field (sx (param :gp-field)))
    (gs-aux-reg! aux-halves (sx (param :gp-halves)))
    (pixel-card-memory (gs-aux-mem vram) 10 0)
    (gs-aux-step pic-row)
    (gs-aux-step pic-c1 (sx (param :gp-fb1-lo)) (sx (param :gp-fb1-hi)))
    (gs-aux-step pic-c2 (sx (param :gp-fb2-lo)) (sx (param :gp-fb2-hi)))
    (gs-aux-step pic-merge (sx (param :gp-pmode)))
    (let ((merge (sx-when-begin (sx (and (< x (param :w)) (< y (param :h)))))))
      (sx-out-write x y (gs-aux-reg c 0) (gs-aux-reg c 1) (gs-aux-reg c 2))
      (sx-when-end merge)))
  (sx-end))

(defconstant +clut-row+ 1024)   ; the first row of the memory the GS's CLUT buffer is kept in
(defconstant +clut-rows+ 1024)  ; the ring of CLUT rows: rows 1024 to 2047, all the rows past the GS's words

(defun gsvk-clut-shader ()
  "CLUT load shader derived from GS-AUX:CLUT-LOAD (reads previous entries from :GC-PREV, writes :GC-ROW)."
  (sx-begin)
  (gs-aux-clear)
  (let ((e (sx-gid 0)))
    (gs-aux-reg! x e)
    (gs-aux-reg! keep (sx (if (< e (param :w)) 1 0)))
    (gs-aux-reg! aux-csm (sx (param :gc-csm)))
    (gs-aux-reg! aux-cpsm (sx (param :gc-psm)))
    (gs-aux-reg! aux-bp (sx (param :gc-bp)))
    (gs-aux-reg! aux-bw (sx (param :gc-bw)))
    (gs-aux-reg! aux-dx (sx (param :gc-x)))
    (gs-aux-reg! aux-dy (sx (param :gc-y)))
    (gs-aux-reg! aux-four (sx (param :gc-four)))
    (gs-aux-reg! aux-base (sx (param :gc-base)))
    (pixel-card-memory (gs-aux-mem vram) 10 0)
    (pixel-card-memory (gs-aux-mem clut) 10 (sx (param :gc-prev)))
    (gs-aux-step clut-load)
    (pixel-card-memory (gs-aux-mem clut) 10 (sx (param :gc-row)))
    (pixel-card-stores 0))
  (sx-end))

;;; ---- drawing: one shader of all that the rules of a row and of a pixel can be (src/isa/gs/prim.lisp, pixel.lisp) ----------

(define-pixel-batch (gs-batch (g gsm))
  :programs ((core::gs-gs-row-nodes *gs-row-program*
              row (bound0 bound1 bound2) (value0) (value1 value2 value3 value4) (value5 value6) (weighed0 weighed1) (weighed2) (level))
             (core::gs-gs-pixel-nodes *gs-pixel-program*
              begin cover (:while keep)
              (weigh0) (weigh1) (weigh2) (stride) (depth) (gouraud) (shaded) (haze) (across) (down) (along) (project) (stretch)
              (place scissor) (:while keep) (scanmsk)
              (texsize texpoint clamp0 (texel :also (texel-before) :rows ((vram texels))) texa)
              (filter0 clamp1 (texel :also (texel-before) :rows ((vram texels))) texa
               filter1 clamp2 (texel :also (texel-before) :rows ((vram texels))) texa
               filter2 clamp3 (texel :also (texel-before) :rows ((vram texels))) texa filter3)
              (tfx) (fog) (atest) fload (date) (zload ztest) (plain) (pabe) (blend) (dither) colclamp (fba) (zstore) fstore))
  :x x :y y
  :given (texels clut)
  :memories ((vram :card 1024) (clut :card 1024 clut)))

(defconstant +snap-row+ 2048)  ; the first row of the copy of pages a primitive samples and writes (GSQ-COPY-PAGES)

(defun gsvk-copy-shader ()
  "Page snapshot copy shader derived from GS-AUX:COPY-WORD (VRAM rows -> BEFORE at +SNAP-ROW+)."
  (sx-begin)
  (gs-aux-clear)
  (let ((x (sx-gid 0)) (y (sx-gid 1)))
    (gs-aux-reg! x x)
    (gs-aux-reg! y y)
    (gs-aux-reg! aux-row (sx (param :gk-row)))
    (gs-aux-reg! keep (sx (if (and (< x (param :w)) (< y (param :h))) 1 0)))
    (pixel-card-memory (gs-aux-mem vram) 10 0)
    (pixel-card-memory (gs-aux-mem before) 10 (sx (param :gk-to)))
    (gs-aux-step copy-word)
    (pixel-card-stores 0))
  (sx-end))
