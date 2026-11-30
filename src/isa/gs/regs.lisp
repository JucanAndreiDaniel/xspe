;;;; regs.lisp - the GS's general registers as an ISA: addresses, fields, semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The GS's instructions are writes of a 64-bit value to a general
;;;; register [GSUM] "General Purpose Registers", as the RSX's are method
;;;; writes (src/isa/rsx). Each register is described once:
;;;;
;;;;   (defgsreg TEST (#x47 #x48) ((ate 0 1) (atst 1 3) (alpha-ref 4 8) ...)
;;;;     "Pixel test control"
;;;;     body)
;;;;
;;;; with its address (or one per drawing context, the _1 and _2 pair:
;;;; CTX is bound to 0 or 1), its fields as (name lowest-bit size), and a
;;;; body run after the value is stored in (gsm-reg g address), with G the
;;;; GS, VALUE the 64-bit value and each field bound to its value. Most
;;;; registers only configure the next primitives: their bodies record
;;;; what the abstract graphics state (src/core/gfx.lisp) can say of them
;;;; (scissor, depth test, alpha test, blending, topology), and drawing
;;;; (draw.lisp) reads the stored values. GS-WRITE, generated from the
;;;; table, stores and runs the body. Field layouts are the manual's, as
;;;; PCSX2's GSRegs.h [PCSX2] gives them too.

(in-package :isa.gs)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *gs-regs* nil "((name addresses fields doc body) ...), in definition order"))

(defmacro defgsreg (name addresses fields &rest doc-and-body)
  (let* ((addresses (if (listp addresses) addresses (list addresses)))
         (doc (if (stringp (car doc-and-body)) (car doc-and-body) ""))
         (body (if (stringp (car doc-and-body)) (cdr doc-and-body) doc-and-body)))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (setq *gs-regs* (append (remove ',name *gs-regs* :key #'car)
                               (list '(,name ,addresses ,fields ,doc ,body))))
       ',name)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun gs-reg-entry (addr)
    (find-if (lambda (r) (member addr (second r))) *gs-regs*))
  (defun gs-reg-name (addr)
    "the register at ADDR (a symbol), or nil"
    (car (gs-reg-entry addr)))
  (defun gs-reg-addresses (name)
    (second (find name *gs-regs* :key #'car :test #'string=)))
  (defun gs-reg-fields (name)
    (third (find name *gs-regs* :key #'car :test #'string=)))
  (defun gs-reg-case-clause (r)
    (destructuring-bind (name addresses fields doc body) r
      (declare (ignore name doc))
      (loop for a in addresses for ctx from 0
            collect `(,a (let ((ctx ,ctx)
                               ,@(mapcar (lambda (f) `(,(first f) (ldb (byte ,(third f) ,(second f)) value)))
                                         fields))
                           (declare (ignorable ctx ,@(mapcar #'first fields)))
                           ,@body))))))

;; (greg name [ctx]): the stored value of register NAME (of context CTX)
(defmacro greg (name &optional (ctx 0))
  (let ((as (gs-reg-addresses name)))
    (unless as (error "no GS register ~A" name))
    (if (cdr as)
        `(aref (gsm-reg g) (+ ,(first as) ,ctx))
        `(aref (gsm-reg g) ,(first as)))))

;;; ---- enumerants to the abstract state ------------------------------------------------------

;; TEST.ATST [GSUM]: 0 NEVER 1 ALWAYS 2 LESS 3 LEQUAL 4 EQUAL 5 GEQUAL 6 GREATER 7 NOTEQUAL
(defun gs-atst-compare (atst)
  (declare (type (unsigned-byte 8) atst))
  (case atst
    (0 (gfx-code compare-op never)) (1 (gfx-code compare-op always)) (2 (gfx-code compare-op less))
    (3 (gfx-code compare-op less-or-equal)) (4 (gfx-code compare-op equal))
    (5 (gfx-code compare-op greater-or-equal)) (6 (gfx-code compare-op greater))
    (t (gfx-code compare-op not-equal))))

;; TEST.ZTST: 0 NEVER 1 ALWAYS 2 GEQUAL 3 GREATER (a greater Z is nearer)
(defun gs-ztst-compare (ztst)
  (declare (type (unsigned-byte 8) ztst))
  (case ztst
    (0 (gfx-code compare-op never)) (1 (gfx-code compare-op always))
    (2 (gfx-code compare-op greater-or-equal)) (t (gfx-code compare-op greater))))

;; PRIM.PRIM: 0 point 1 line 2 line strip 3 triangle 4 triangle strip 5 fan 6 sprite
(defun gs-prim-topology (p)
  (declare (type (unsigned-byte 8) p))
  (case p
    (0 (gfx-code topology point-list)) (1 (gfx-code topology line-list)) (2 (gfx-code topology line-strip))
    (3 (gfx-code topology triangle-list)) (4 (gfx-code topology triangle-strip))
    (5 (gfx-code topology triangle-fan))
    (t (gfx-code topology quad-list))))            ; a sprite: an axis-aligned rectangle of 2 vertices

;;; ---- the registers -------------------------------------------------------------------------

(defgsreg PRIM #x00 ((prim 0 3) (iip 3 1) (tme 4 1) (fge 5 1) (abe 6 1) (aa1 7 1) (fst 8 1)
                     (ctxt 9 1) (fix 10 1))
  "Drawing primitive setting: the type starts a new primitive (the queue is emptied)"
  (setf (gsm-vn g) 0 (gsm-vstrip g) 0)
  (let ((gfx (gsm-gfx g)))
    (setf (gs primitive topology) (gs-prim-topology prim)
          (gs raster shade-model) (if (= iip 1) (gfx-code shade-model smooth) (gfx-code shade-model flat))
          (gs blend 0 enable) abe)))

(defgsreg RGBAQ #x01 ((r 0 8) (gg 8 8) (b 16 8) (a 24 8) (q 32 32))
  "Vertex colour and Q"
  (setf (gsm-cur-c g) (ldb (byte 32 0) value) (gsm-cur-q g) (bits-f32 q)))

(defgsreg ST #x02 ((s 0 32) (tt 32 32))
  "Vertex texture coordinates S, T (floats)"
  (setf (gsm-cur-s g) (bits-f32 s) (gsm-cur-t g) (bits-f32 tt)))

(defgsreg UV #x03 ((u 0 14) (v 16 14))
  "Vertex texel coordinates U, V (12.4 fixed point)"
  (setf (gsm-cur-u g) u (gsm-cur-v g) v))

(defgsreg XYZF2 #x04 ((x 0 16) (y 16 16) (z 32 24) (f 56 8))
  "Vertex position, depth and fog; a drawing kick"
  (gs-kick g x y z f 1))

(defgsreg XYZ2 #x05 ((x 0 16) (y 16 16) (z 32 32))
  "Vertex position and depth; a drawing kick"
  (gs-kick g x y z (gsm-cur-f g) 1))

(defgsreg TEX0 (#x06 #x07) ((tbp0 0 14) (tbw 14 6) (psm 20 6) (tw 26 4) (th 30 4) (tcc 34 1) (tfx 35 2)
                            (cbp 37 14) (cpsm 51 4) (csm 55 1) (csa 56 5) (cld 61 3))
  "Texture: base, width, format, size, function, CLUT; loads the CLUT as CLD says"
  (gs-clut-load g value))

(defgsreg CLAMP (#x08 #x09) ((wms 0 2) (wmt 2 2) (minu 4 10) (maxu 14 10) (minv 24 10) (maxv 34 10))
  "Texture wrap modes")

(defgsreg FOG #x0A ((f 56 8))
  "Vertex fog coefficient"
  (setf (gsm-cur-f g) f))

(defgsreg XYZF3 #x0C ((x 0 16) (y 16 16) (z 32 24) (f 56 8))
  "Vertex position, depth and fog; no drawing kick"
  (gs-kick g x y z f 0))

(defgsreg XYZ3 #x0D ((x 0 16) (y 16 16) (z 32 32))
  "Vertex position and depth; no drawing kick"
  (gs-kick g x y z (gsm-cur-f g) 0))

(defgsreg TEX1 (#x14 #x15) ((lcm 0 1) (mxl 2 3) (mmag 5 1) (mmin 6 3) (mtba 9 1) (l 19 2) (k 32 12))
  "Texture filtering and level of detail")

(defgsreg TEX2 (#x16 #x17) ((psm 20 6) (cbp 37 14) (cpsm 51 4) (csm 55 1) (csa 56 5) (cld 61 3))
  "TEX0's format and CLUT fields alone; loads the CLUT as CLD says"
  (let* ((a (+ #x06 ctx))
         (tex0 (dpb (ldb (byte 6 20) value) (byte 6 20) (aref (gsm-reg g) a))))
    (setq tex0 (dpb (ldb (byte 27 37) value) (byte 27 37) tex0))
    (setf (aref (gsm-reg g) a) tex0)
    (gs-clut-load g tex0)))

(defgsreg XYOFFSET (#x18 #x19) ((ofx 0 16) (ofy 32 16))
  "The offset of the primitive coordinate system (12.4)")

(defgsreg PRMODECONT #x1A ((ac 0 1))
  "1: PRIM's attributes apply, 0: PRMODE's")

(defgsreg PRMODE #x1B ((iip 3 1) (tme 4 1) (fge 5 1) (abe 6 1) (aa1 7 1) (fst 8 1) (ctxt 9 1) (fix 10 1))
  "Primitive attributes when PRMODECONT.AC is 0")

(defgsreg TEXCLUT #x1C ((cbw 0 6) (cou 6 6) (cov 12 10))
  "CLUT position for CSM2")

(defgsreg SCANMSK #x22 ((msk 0 2))
  "Raster mask: 2 skips even lines, 3 odd lines")

(defgsreg MIPTBP1 (#x34 #x35) ((tbp1 0 14) (tbw1 14 6) (tbp2 20 14) (tbw2 34 6) (tbp3 40 14) (tbw3 54 6))
  "Mipmap levels 1-3")

(defgsreg MIPTBP2 (#x36 #x37) ((tbp4 0 14) (tbw4 14 6) (tbp5 20 14) (tbw5 34 6) (tbp6 40 14) (tbw6 54 6))
  "Mipmap levels 4-6")

(defgsreg TEXA #x3B ((ta0 0 8) (aem 15 1) (ta1 32 8))
  "Alpha of 16 and 24-bit texels")

(defgsreg FOGCOL #x3D ((fcr 0 8) (fcg 8 8) (fcb 16 8))
  "Fog colour")

(defgsreg TEXFLUSH #x3F ()
  "Texture page buffer flush: nothing to do, texels are read from local memory")

(defgsreg SCISSOR (#x40 #x41) ((scax0 0 11) (scax1 16 11) (scay0 32 11) (scay1 48 11))
  "Scissor rectangle, inclusive, in window coordinates"
  (let ((gfx (gsm-gfx g)))
    (setf (gs scissor 0 x) scax0 (gs scissor 0 y) scay0
          (gs scissor 0 width) (if (>= scax1 scax0) (+ 1 (- scax1 scax0)) 0)
          (gs scissor 0 height) (if (>= scay1 scay0) (+ 1 (- scay1 scay0)) 0))))

(defgsreg ALPHA (#x42 #x43) ((a 0 2) (b 2 2) (c 4 2) (d 6 2) (fix 32 8))
  "Alpha blending: ((A - B) * C >> 7) + D; A B D: 0 Cs 1 Cd 2 zero, C: 0 As 1 Ad 2 FIX")

(defgsreg DIMX #x44 ()
  "The dither matrix: 4 x 4 signed 3-bit values, row-major, 4 bits apart")

(defgsreg DTHE #x45 ((dthe 0 1))
  "Dithering on")

(defgsreg COLCLAMP #x46 ((clamp 0 1))
  "1: colours clamp to 0..255, 0: they wrap (the low 8 bits)")

(defgsreg TEST (#x47 #x48) ((ate 0 1) (atst 1 3) (alpha-ref 4 8) (afail 12 2) (date 14 1) (datm 15 1)
                            (zte 16 1) (ztst 17 2))
  "Pixel tests: alpha, destination alpha, depth"
  (let ((gfx (gsm-gfx g)))
    (setf (gs alpha-test enable) ate (gs alpha-test compare) (gs-atst-compare atst)
          (gs alpha-test reference) (/ (float alpha-ref 1.0) 255.0)
          (gs depth test) zte (gs depth compare) (gs-ztst-compare ztst))))

(defgsreg PABE #x49 ((pabe 0 1))
  "Per-pixel blending: only where the source alpha's top bit is set")

(defgsreg FBA (#x4A #x4B) ((fba 0 1))
  "Alpha correction: the stored alpha's top bit set")

(defgsreg FRAME (#x4C #x4D) ((fbp 0 9) (fbw 16 6) (psm 24 6) (fbmsk 32 32))
  "Frame buffer: base (2048-word pages), width (64 pixels), format, write mask")

(defgsreg ZBUF (#x4E #x4F) ((zbp 0 9) (psm 24 4) (zmsk 32 1))
  "Depth buffer: base, format (PSMZ*, the low 4 bits), write mask"
  (let ((gfx (gsm-gfx g)))
    (setf (gs depth write) (- 1 zmsk))))

(defgsreg BITBLTBUF #x50 ((sbp 0 14) (sbw 16 6) (spsm 24 6) (dbp 32 14) (dbw 48 6) (dpsm 56 6))
  "Transfer source and destination buffers")

(defgsreg TRXPOS #x51 ((ssax 0 11) (ssay 16 11) (dsax 32 11) (dsay 48 11) (dir 59 2))
  "Transfer rectangles' corners and the direction of a local copy")

(defgsreg TRXREG #x52 ((rrw 0 12) (rrh 32 12))
  "Transfer rectangle size")

(defgsreg TRXDIR #x53 ((xdir 0 2))
  "Transfer activation: 0 host to local, 1 local to host, 2 local to local, 3 none"
  (gs-xfer-start g xdir))

(defgsreg HWREG #x54 ()
  "Transfer data, host to local"
  (gs-hwreg g value))

(defgsreg SIGNAL #x60 ((id 0 32) (idmsk 32 32))
  "SIGNAL event: SIGLBLID's signal id under the mask, CSR.SIGNAL"
  (let* ((old (aref (gsm-priv g) 24))
         (sig (logior (logand (ldb (byte 32 0) old) (wrap 32 (lognot idmsk))) (logand id idmsk))))
    (setf (aref (gsm-priv g) 24) (logior (logand old #xFFFFFFFF00000000) sig)))
  (gs-event g 0))

(defgsreg FINISH #x61 ()
  "FINISH event: CSR.FINISH once drawing is done (at once here)"
  (gs-event g 1))

(defgsreg LABEL #x62 ((id 0 32) (idmsk 32 32))
  "SIGLBLID's label id under the mask"
  (let ((old (aref (gsm-priv g) 24)))
    (setf (aref (gsm-priv g) 24)
          (logior (logand old #xFFFFFFFF)
                  (ash (logior (logand (ash old -32) (wrap 32 (lognot idmsk))) (logand id idmsk)) 32)))))

;;; ---- the dispatcher ------------------------------------------------------------------------

(declaim (notinline gs-event))
(defun gs-event (g bit)
  "the SIGNAL (BIT 0) or FINISH (1) event: its CSR bit; a machine reads CSR and IMR for the interrupt"
  (declare (type gsm g) (type (unsigned-byte 8) bit))
  (setf (gsm-csr g) (logior (gsm-csr g) (ash 1 bit)))
  (setf (gsm-events g) (wrap 32 (+ (gsm-events g) 1)))
  nil)

(defmacro define-gs-write ()
  `(defun gs-write (g addr value)
     "write VALUE to the general register at ADDR: store it, then its semantics"
     (declare (type gsm g) (type (unsigned-byte 8) addr) (type (unsigned-byte 64) value))
     (setf (aref (gsm-reg g) (logand addr #x7F)) value)
     (case addr
       ,@(loop for r in *gs-regs* append (gs-reg-case-clause r))
       (otherwise (setf (gsm-unknown g) (wrap 32 (+ (gsm-unknown g) 1)))))
     nil))

(define-gs-write)
