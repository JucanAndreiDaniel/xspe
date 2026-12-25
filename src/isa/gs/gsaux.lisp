;;;; gsaux.lisp - the GS's display circuits, CLUT load, host-to-local transfer, and page snapshot as DEFINSN rules.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each non-primitive GS operation on local memory is declared once here in the ISA GS-AUX on GSM (state.lisp),
;;;; reusing the swizzled address and bitfield macros of pixel.lisp (GS-PLACE-READ, GS-PLACE-WRITE) and the
;;;; privileged register encodings of priv.lisp (DISPFB1, DISPFB2, PMODE). CORE:DEFINE-PIXEL-NODES lowers these
;;;; rules into host-neutral core:grv graphs shared by every compute-raster host.

(in-package :isa.gs)

(defmacro defgsaux (name stage reg doc &body body)
  "the instruction NAME of stage STAGE in GS-AUX, its 64-bit word REG's fields (or don't-care bits when REG is nil)"
  (let ((tail (if reg
                  (let ((e (insn-encoding (gs-reg-insn reg))))
                    (subseq e (position #\Space e)))
                  (format nil " ~A" (fields-encoding 64 ())))))
    `(definsn gs-aux ,name ,(format nil "~8,'0B~A" stage tail)
       (:doc ,doc)
       ,@body)))

(defmacro gs-circuit-color-expr (psm fbp fbw dbx dby)
  "display circuit pixel at (X, AUX-ROW) as A8B8G8R8 (priv.lisp GS-CIRCUIT-PIXEL, lmem.lisp GS-COLOR32)"
  `(let* ((px (logand (+ ,dbx (logand (reg x) 2047)) 2047))
          (py (logand (+ ,dby (logand (reg aux-row) 2047)) 2047))
          (v (gs-place-read vram ,psm (* 32 ,fbp) ,fbw px py)))
     (declare (type (unsigned-byte 32) px py v))
     (case ,psm
       ((#x02 #x0A #x32 #x3A)
        (logior (ash (ldb (byte 5 0) v) 3) (ash (ldb (byte 5 5) v) 11) (ash (ldb (byte 5 10) v) 19)
                (if (logbitp 15 v) #x80000000 0)))
       ((#x01 #x31) (logand v #xFFFFFF))
       (t v))))

;;; ---- display circuits and PCRTC merge (priv.lisp, GS-DISPLAY-PIXEL) --------------------------------

(defgsaux pic-row #x01 nil "Interlaced/progressive display row (GS-DISPLAY-ROW): (Y - min(Y, FIELD)) >> HALVES"
  (let ((r (if (> (reg y) (reg aux-field)) (wrap 32 (- (reg y) (reg aux-field))) 0)))
    (declare (type (unsigned-byte 32) r))
    (set-registers (aux-row (ash r (- (reg aux-halves)))))))

(defgsaux pic-c1 #x02 DISPFB1 "Read display circuit 1's pixel at (X, AUX-ROW) as A8B8G8R8"
  (set-registers (aux-c1 (gs-circuit-color-expr psm fbp fbw dbx dby))))

(defgsaux pic-c2 #x03 DISPFB2 "Read display circuit 2's pixel at (X, AUX-ROW) as A8B8G8R8"
  (set-registers (aux-c2 (gs-circuit-color-expr psm fbp fbw dbx dby))))

(defgsaux pic-merge #x04 PMODE "PCRTC merge of circuits 1 and 2 by PMODE into 8-bit RGB (C 0..2)"
  (let* ((c1 (reg aux-c1)) (c2 (reg aux-c2))
         (a (min 255 (* 2 (if (= mmod 1) alp (ldb (byte 8 24) c1)))))
         (ia (- 255 a))
         (mr (wrap 8 (floor (+ (* a (ldb (byte 8 0) c1)) (* ia (ldb (byte 8 0) c2))) 255)))
         (mg (wrap 8 (floor (+ (* a (ldb (byte 8 8) c1)) (* ia (ldb (byte 8 8) c2))) 255)))
         (mb (wrap 8 (floor (+ (* a (ldb (byte 8 16) c1)) (* ia (ldb (byte 8 16) c2))) 255)))
         (both (and (= en1 1) (= en2 1)))
         (one (if (= en2 1) c2 (if (= en1 1) c1 0))))
    (declare (type (unsigned-byte 32) c1 c2 a ia mr mg mb one))
    (set-registers
      ((c 0) (if both mr (ldb (byte 8 0) one)))
      ((c 1) (if both mg (ldb (byte 8 8) one)))
      ((c 2) (if both mb (ldb (byte 8 16) one))))))

;;; ---- CLUT load (draw.lisp, GS-CLUT-LOAD) -----------------------------------------------------------

(defgsaux clut-load #x05 nil "Load CLUT entry X mod 256 from VRAM (CSM1 8x2/16x16 or CSM2 row), keeping others"
  (let* ((e (logand (reg x) 255))
         (four (reg aux-four))
         (csm (reg aux-csm))
         (psm (reg aux-cpsm))
         (bp (reg aux-bp))
         (bw (reg aux-bw))
         (i (logand (wrap 32 (- e (reg aux-base))) 255))
         (k (logior (logand i #xE7) (ash (logand i 8) 1) (ash (logand i 16) -1)))
         (cx (if (= csm 0)
                 (if (= four 1) (logand i 7) (logand k 15))
                 (logand (+ (reg aux-dx) i) 2047)))
         (cy (if (= csm 0)
                 (if (= four 1) (ash i -3) (ash k -4))
                 (reg aux-dy)))
         (loaded (gs-place-read vram psm bp bw cx cy))
         (kept (reg clut e)))
    (declare (type (unsigned-byte 32) e four csm psm bp bw i k cx cy loaded kept))
    (when (= (reg keep) 1)
      (set-reg clut e (if (or (= four 0) (< i 16)) loaded kept)))))

;;; ---- host-to-local transfer pixel unpack & store (xfer.lisp) ---------------------------------------

(defgsaux xfer-pixel #x06 nil "Unpack one host-to-local transfer pixel from AUX-W0/AUX-W1 at AUX-SH and write to VRAM"
  (let* ((sh (reg aux-sh))
         (raw (logior (ash (reg aux-w0) (- sh))
                      (if (> sh 0) (wrap 32 (ash (reg aux-w1) (logand (wrap 32 (- 32 sh)) 31))) 0)))
         (rw (max 1 (reg aux-rw)))
         (idx (reg aux-i))
         (px (logand (+ (reg aux-dx) (logand (mod idx rw) 2047)) 2047))
         (py (logand (+ (reg aux-dy) (logand (floor idx rw) 2047)) 2047))
         (psm (reg aux-psm))
         (bp (reg aux-bp))
         (bw (reg aux-bw)))
    (declare (type (unsigned-byte 32) sh raw rw idx px py psm bp bw))
    (gs-place-write (= (reg keep) 1) vram psm bp bw px py raw)))

;;; ---- pre-primitive page snapshot copy (BEFORE <- VRAM) ---------------------------------------------

(defgsaux copy-word #x07 nil "Copy one local memory word (X, (AUX-ROW + Y) mod 1024) from VRAM into BEFORE"
  (let* ((cx (logand (reg x) 1023))
         (r (logand (+ (logand (reg aux-row) 1023) (logand (reg y) 1023)) 1023))
         (a (logior (ash r 10) cx)))
    (declare (type (unsigned-byte 32) cx r a))
    (when (= (reg keep) 1)
      (set-reg before a (reg vram a)))))
