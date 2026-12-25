;;;; tmem.lisp - TMEM: the texture loads, tiles and palettes, and the texture unit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [AETHER64] src/rdp/rdp_tmem.c (and rdp_internal.h's
;;;; tex_shift_coord), translated. TMEM is 4 KiB in four banks of 16-bit
;;;; words: 2048 words, word w in bank (w & 3); four words make the 64-bit
;;;; word a tile's base and line count in. The lower 1024 words and the
;;;; upper 1024 are the two halves. What the loads and the texture unit
;;;; agree on:
;;;;
;;;;   - rows with odd t have the two 32-bit halves of each 64-bit word
;;;;     swapped (a 2x2 texel neighbourhood is then in four banks);
;;;;   - 32-bit RGBA texels are split: red and green in the lower half,
;;;;     blue and alpha at the same place in the upper; YUV splits chroma
;;;;     and luma the same way;
;;;;   - palettes (TLUTs) are in the upper half, each entry four words:
;;;;     Load TLUT writes the colour to all four, a filtered lookup reads
;;;;     another copy for each of its four taps.
;;;;
;;;; The loads go as the chip does them, one 64-bit word of the source a
;;;; step, because what is left is visible: a load whose line is not the
;;;; one the texture is read with, a block load that walks its rows with
;;;; DxT, a palette load of more than one row, a 4-bit load ("not a real
;;;; mode: the chip just creeps"). The texture unit: shift, the tile's
;;;; offset, clamp, mirror and mask, then point sampling, the three-tap
;;;; bilinear filter (a four-tap average at the exact centre with
;;;; mid-texel), or the colour convert unit (YUV to RGB with K0-K3), in
;;;; either of the two cycles. LOD (mipmaps, detail, sharpen) is not in
;;;; [AETHER64]: the combiner's LOD fraction is 0 (pixel.lisp).
;;;;
;;;; LLE (grep ';; LLE:'):
;;;;   - counting 64-bit TMEM load words in LOAD-ROWS (rdp-tmem-loads) for
;;;;     the machine's DPC_TMEM counter (src/sys/n64/dp.lisp); the loads'
;;;;     and the filter's quirks cost nothing a game's texel does not also
;;;;     pay.

(in-package :isa.rdp)

;;; ---- TMEM's 16-bit words --------------------------------------------------------------------

(defmacro tmem-word (rdp w)
  `(let ((i (* (logand ,w #x7FF) 2)) (tm (rdp-tmem ,rdp)))
     (logior (ash (aref tm i) 8) (aref tm (+ i 1)))))

(defmacro set-tmem-word (rdp w v)
  `(let ((i (* (logand ,w #x7FF) 2)) (tm (rdp-tmem ,rdp)) (x ,v))
     (setf (aref tm i) (ldb (byte 8 8) x) (aref tm (+ i 1)) (ldb (byte 8 0) x))))

;;; ---- loads ----------------------------------------------------------------------------------

(defun rdram-qword (rdp addr wrap)
  "eight bytes of the texture image from ADDR, aligned or not: a load that moves eight bytes a
   step reads straight across 64-bit words; one that moves less (WRAP: a palette load, a 4-bit
   load) rereads the aligned word it is in, rotated"
  (declare (type rdp rdp) (type u32 addr) (type u8 wrap))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (i 8)
      (setq v (logior (wrap 64 (ash v 8))
                      (rdram-byte rdp (if (on wrap)
                                          (logior (logand addr #xFFFFFFF8) (logand (+ addr i) 7))
                                          (wrap 32 (+ addr i)))))))
    v))

(defun load-slot (rdp tile s tt)
  "the four TMEM words (bank order, in PX-LS, without the half) that one step of a load writes
   for the texel at (S, TT) of TILE; -> 2 * upper + flipped: in the upper half, and for 32-bit
   and YUV loads banks 2 and 3 first"
  (declare (type rdp rdp) (type u8 tile) (type s32 s tt))
  (let* ((size (aref (rdp-t-size rdp) tile)) (fmt (aref (rdp-t-format rdp) tile))
         (tbase (+ (logand (* (aref (rdp-t-line rdp) tile) tt) #x1FF) (aref (rdp-t-tmem rdp) tile)))
         (shorts (logand (cond ((or (= size +siz-8+) (= fmt +fmt-yuv+)) (ash s -1))
                               ((>= size +siz-16+) s)
                               (t (ash s -2)))
                         #x7FF))
         (flipped (logxor (ldb (byte 1 1) shorts) (logand tt 1)))
         (w0 (logand (+ (ash tbase 2) shorts) #x7FD))
         (ls (px-ls (rdp-px rdp))))
    (dotimes (k 4)
      (let ((w (logand (+ w0 k) #x7FF)))
        (when (on (logand tt 1)) (setq w (logxor w 2)))
        (setf (aref ls (logand w 3)) (logand w #x3FF))))
    (logior (ash (ldb (byte 1 10) w0) 1) flipped)))

;; the kinds of load
(defconstant +load-tile+ 0)
(defconstant +load-block+ 1)
(defconstant +load-tlut+ 2)

(defun load-rows (rdp kind tile row0 row1 x0 x1 s0 t0 dsdx dtdx)
  "the loop the three loads share: rows ROW0..ROW1 of the texture image, texels X0..X1 of
   each, a 64-bit word a step (a palette load: an entry); (S0, T0), s10.5 << 16, is the tile
   place of the first word, DSDX and DTDX move it each word"
  (declare (type rdp rdp) (type u8 kind tile) (type s32 row0 row1 x0 x1 s0 t0 dsdx dtdx))
  (let* ((isize (rdp-ti-size rdp))
         (tlut (= kind +load-tlut+)) (quad (/= kind +load-tile+))
         (texels (cond ((= isize +siz-4+) 2) ((= isize +siz-8+) 8) ((= isize +siz-16+) (if tlut 1 4)) (t 2)))
         (bytes (cond ((= isize +siz-4+) 1) ((= isize +siz-8+) 8) ((= isize +siz-16+) (if tlut 2 8)) (t 8)))
         (fmt (aref (rdp-t-format rdp) tile))
         (layout (cond ((= fmt +fmt-yuv+) 0)
                       ((and (= fmt +fmt-rgba+) (= (aref (rdp-t-size rdp) tile) +siz-32+)) 1)
                       (t 2)))
         (sl3 (ash (aref (rdp-t-sl rdp) tile) 3)) (tl3 (ash (aref (rdp-t-tl rdp) tile) 3))
         (ls (px-ls (rdp-px rdp))))
    (when (or (< x1 x0) (< row1 row0))
      (return-from load-rows nil))
    (let ((len (logand (+ (- x1 x0) 1) #xFFF))
          (ds (logand dsdx (lognot #x1F))) (dt (logand dtdx (lognot #x1F))))
      (loop for row from row0 to row1 do
        (let* ((index (wrap 32 (+ (* (rdp-ti-width rdp) row) x0)))
               (src (wrap 32 (+ (rdp-ti-addr rdp)
                                (if (= isize +siz-4+) (ash index -1) (ash index (- isize 1))))))
               (s (wrap 32 s0))
               (tc (wrap 32 (+ t0 (* (- row row0) #x200000)))))
          (declare (type u32 index src s tc))
          (loop for j from 0 below len by texels do
            (let* ((ss (ash (- (sext 16 (ash s -16)) sl3) (if quad -3 -5)))
                   (st (ash (- (sext 16 (ash tc -16)) tl3) (if quad -3 -5)))
                   (where (load-slot rdp tile ss st))
                   (q (rdram-qword rdp src (bool (< bytes 8)))))
              (declare (type u64 q))
              (when (and tlut (not (logbitp 0 src)))
                (setq q (* (ash q -48) #x0001000100010001)))
              (if (= layout 2)
                  (let ((half (if (logbitp 1 where) #x400 0))
                        (first (if (on (logand st 1)) 16 48)))
                    (set-tmem-word rdp (logior (aref ls 0) half) (ldb (byte 16 first) q))
                    (set-tmem-word rdp (logior (aref ls 1) half) (ldb (byte 16 (- first 16)) q))
                    (set-tmem-word rdp (logior (aref ls 2) half) (ldb (byte 16 (logxor first 32)) q))
                    (set-tmem-word rdp (logior (aref ls 3) half) (ldb (byte 16 (- (logxor first 32) 16)) q)))
                  (let ((lo0 0) (lo1 0) (hi0 0) (hi1 0)
                        (a (aref ls (if (logbitp 0 where) 2 0)))
                        (b (aref ls (if (logbitp 0 where) 3 1))))
                    (declare (type u16 lo0 lo1 hi0 hi1))
                    (if (= layout 1)
                        ;; RG | BA of two texels
                        (setq lo0 (ldb (byte 16 48) q) lo1 (ldb (byte 16 16) q)
                              hi0 (ldb (byte 16 32) q) hi1 (ldb (byte 16 0) q))
                        ;; U V | Y Y of two texel pairs
                        (setq lo0 (logior (ash (ldb (byte 8 56) q) 8) (ldb (byte 8 40) q))
                              lo1 (logior (ash (ldb (byte 8 24) q) 8) (ldb (byte 8 8) q))
                              hi0 (logior (ash (ldb (byte 8 48) q) 8) (ldb (byte 8 32) q))
                              hi1 (logior (ash (ldb (byte 8 16) q) 8) (ldb (byte 8 0) q))))
                    (set-tmem-word rdp a lo0)
                    (set-tmem-word rdp b lo1)
                    (set-tmem-word rdp (logior a #x400) hi0)
                    (set-tmem-word rdp (logior b #x400) hi1)))
              ;; LLE: count 64-bit TMEM load words for the machine's DPC_TMEM counter (src/sys/n64/dp.lisp)
              (build-case (:hle nil)
                          (t (setf (rdp-tmem-loads rdp) (wrap 64 (+ (rdp-tmem-loads rdp) 1)))))
              (setq s (logand (wrap 32 (+ s ds)) #xFFFFFFE0)
                    tc (logand (wrap 32 (+ tc dt)) #xFFFFFFE0)
                    src (wrap 32 (+ src bytes))))))))
    nil))

(defun load-tile (rdp w kind)
  "Load Tile (and Load TLUT, the same aimed at the palettes): a rectangle of the texture image,
   10.2 corners, row by row; the corners become the tile's"
  (declare (type rdp rdp) (type u64 w) (type u8 kind))
  (let ((tile (ldb (byte 3 24) w)))
    (setf (aref (rdp-t-sl rdp) tile) (ldb (byte 12 44) w) (aref (rdp-t-tl rdp) tile) (ldb (byte 12 32) w)
          (aref (rdp-t-sh rdp) tile) (ldb (byte 12 12) w) (aref (rdp-t-th rdp) tile) (ldb (byte 12 0) w))
    (let ((sl (aref (rdp-t-sl rdp) tile)) (tl (aref (rdp-t-tl rdp) tile)))
      (load-rows rdp kind tile (ash tl -2) (ash (aref (rdp-t-th rdp) tile) -2)
                 (ash sl -2) (ash (aref (rdp-t-sh rdp) tile) -2)
                 (ash sl 19) (ash tl 19) (ash (ash #x200 (- (rdp-ti-size rdp))) 16) 0))))

(defun tmem-load-tile (rdp w) (declare (type rdp rdp) (type u64 w)) (load-tile rdp w +load-tile+))
(defun tmem-load-tlut (rdp w) (declare (type rdp rdp) (type u64 w)) (load-tile rdp w +load-tlut+))

(defun tmem-load-block (rdp w)
  "Load Block: a run of texels SL..SH (whole texels) from row TL; DxT (1.11) is added to T for
   every 64-bit word, which is what moves on to the tile's next row"
  (declare (type rdp rdp) (type u64 w))
  (let ((tile (ldb (byte 3 24) w))
        (sl (ldb (byte 12 44) w)) (tl (ldb (byte 12 32) w)) (sh (ldb (byte 12 12) w)) (dxt (ldb (byte 12 0) w)))
    (setf (aref (rdp-t-sl rdp) tile) sl (aref (rdp-t-tl rdp) tile) tl
          (aref (rdp-t-sh rdp) tile) sh (aref (rdp-t-th rdp) tile) dxt)
    (unless (or (< sh sl) (> (+ (- sh sl) 1) 2048))
      (let ((row (logand tl #x3FF)))
        (load-rows rdp +load-block+ tile row row sl sh (ash sl 19) (ash tl 19)
                   (ash (ash #x80 (- (rdp-ti-size rdp))) 16) (ash dxt 8))))))

;;; ---- texel fetch ----------------------------------------------------------------------------
;;; A texel row is BASE (the row's 64-bit word) and ODD (t's parity: the
;;; row's halves swapped, 4 bytes, 2 words). Colours go to an s32 array
;;; at an offset, four channels r g b a.

(defmacro tile-format (rdp tile)
  "formats 5 to 7 do not exist: the texture unit reads them as I"
  `(let ((f (aref (rdp-t-format ,rdp) ,tile))) (if (< f 5) f +fmt-i+)))

(defmacro row-base (rdp tile tt)
  `(+ (* (aref (rdp-t-line ,rdp) ,tile) ,tt) (aref (rdp-t-tmem ,rdp) ,tile)))

(defmacro byte-at (rdp base odd s mask)
  `(aref (rdp-tmem ,rdp) (logand (logxor (+ (ash ,base 3) ,s) (* 4 ,odd)) ,mask)))

(defmacro nibble-at (rdp base odd s mask)
  `(let ((b (aref (rdp-tmem ,rdp) (logand (logxor (ash (+ (ash ,base 4) ,s) -1) (* 4 ,odd)) ,mask))))
     (if (logbitp 0 ,s) (logand b 15) (ash b -4))))

(defmacro word-at (rdp base odd s mask)
  `(tmem-word ,rdp (logand (logxor (+ (ash ,base 2) ,s) (* 2 ,odd)) ,mask)))

(defun fetch-plain (rdp tile base odd s s-uv off)
  "the texel at S of the row (BASE, ODD) of TILE, not through a palette, to the texel scratch
   (PX-TP) at OFF; YUV
   texels are chroma (U V, stored offset by 128, used signed) and luma, the chroma from texel
   S-UV, which the filter takes a step further out for its right taps"
  (declare (type rdp rdp) (type u8 tile odd) (type s64 base) (type s32 s s-uv off))
  (let ((dst (px-tp (rdp-px rdp))) (fmt (tile-format rdp tile)) (size (aref (rdp-t-size rdp) tile)))
    (cond
      ((and (= size +siz-4+) (or (= fmt +fmt-rgba+) (= fmt +fmt-i+)))
       (let ((n (nibble-at rdp base odd s #xFFF)))
         (splat dst off (logior n (ash n 4)))))
      ((and (= size +siz-4+) (= fmt +fmt-ci+))
       (splat dst off (logand (logior (ash (aref (rdp-t-palette rdp) tile) 4) (nibble-at rdp base odd s #xFFF)) #xFF)))
      ((and (= size +siz-4+) (= fmt +fmt-ia+))
       (let* ((n (nibble-at rdp base odd s #xFFF)) (i (logand n #xE))
              (v (logior (ash i 4) (ash i 1) (ash i -2))))
         (set-colour dst off v v v (if (logbitp 0 n) #xFF 0))))
      ((and (= size +siz-8+) (or (= fmt +fmt-rgba+) (= fmt +fmt-ci+) (= fmt +fmt-i+)))
       (splat dst off (byte-at rdp base odd s #xFFF)))
      ((and (= size +siz-8+) (= fmt +fmt-ia+))
       (let* ((p (byte-at rdp base odd s #xFFF))
              (i (logior (logand p #xF0) (ash p -4))) (a (logior (ash (logand p 15) 4) (logand p 15))))
         (set-colour dst off i i i a)))
      ((and (= size +siz-16+) (= fmt +fmt-rgba+))
       (let ((v (word-at rdp base odd s #x7FF)))
         (set-colour dst off (expand5 (ldb (byte 5 11) v)) (expand5 (ldb (byte 5 6) v))
                     (expand5 (ldb (byte 5 1) v)) (if (logbitp 0 v) 255 0))))
      ((and (= size +siz-16+) (= fmt +fmt-ia+))
       (let ((c (word-at rdp base odd s #x7FF)))
         (set-colour dst off (ash c -8) (ash c -8) (ash c -8) (logand c #xFF))))
      ((and (= size +siz-32+) (= fmt +fmt-rgba+))
       (let* ((w (logand (logxor (+ (ash base 2) s) (* 2 odd)) #x3FF))
              (rg (tmem-word rdp w)) (ba (tmem-word rdp (logior w #x400))))
         (set-colour dst off (ash rg -8) (logand rg #xFF) (ash ba -8) (logand ba #xFF))))
      ((and (= size +siz-4+) (= fmt +fmt-yuv+))
       (let* ((y0 (logand (byte-at rdp base odd s-uv #x7FF) #xF0)) (y (logior y0 (ash y0 -4))))
         (set-colour dst off (- y #x80) (- y #x80) y y)))
      ((and (= size +siz-8+) (= fmt +fmt-yuv+))
       (let ((y (byte-at rdp base odd s-uv #x7FF)))
         (set-colour dst off (- y #x80) (- y #x80) y y)))
      ((= fmt +fmt-yuv+)                ; 16 and 32 bits
       (let ((uv (tmem-word rdp (logand (logxor (ash (+ (ash base 3) s-uv) -1) (* 2 odd)) #x3FF))))
         (setf (aref dst off) (- (ash uv -8) #x80) (aref dst (+ off 1)) (- (logand uv #xFF) #x80))
         (if (or (= size +siz-16+) (logbitp 0 s))
             (let ((y (aref (rdp-tmem rdp) (logior #x800 (logand (logxor (+ (ash base 3) s) (* 4 odd)) #x7FF)))))
               (setf (aref dst (+ off 2)) y (aref dst (+ off 3)) y))
             ;; 32-bit YUV keeps the luma of even texels as a word
             (let ((y (tmem-word rdp (logior #x400 (logand (logxor (ash (+ (ash base 3) s) -1) (* 2 odd)) #x3FF)))))
               (setf (aref dst (+ off 2)) (ash y -8)
                     (aref dst (+ off 3)) (logior (logand (ash y -8) 15) (logand y #xF0)))))))
      (t                                ; CI, IA and I at 16 and 32 bits
       (let ((c (word-at rdp base odd s #x7FF)))
         (set-colour dst off (ash c -8) (logand c #xFF) (ash c -8) (logand c #xFF)))))
    nil))

(defun tlut-index (rdp tile base odd s)
  "the palette entry a texel selects; indices only come from the lower half; YUV tiles take an
   8-bit index"
  (declare (type rdp rdp) (type u8 tile odd) (type s64 base) (type s32 s))
  (let ((yuv (= (tile-format rdp tile) +fmt-yuv+)) (size (aref (rdp-t-size rdp) tile))
        (pal (ash (aref (rdp-t-palette rdp) tile) 4)))
    (cond ((= size +siz-4+)
           (if yuv
               (logior pal (ash (byte-at rdp base odd s #x7FF) -4))
               (logior pal (nibble-at rdp base odd s #x7FF))))
          ((= size +siz-8+) (byte-at rdp base odd s #x7FF))
          (yuv (byte-at rdp base odd s #x7FF))
          (t (ash (word-at rdp base odd s #x3FF) -8)))))

(defun tlut-colours (rdp upperrg swap-ba)
  "the colours of the four palette words at PX-QA (entry * 4 + copy) into PX-TP: with the filter
   in the upper triangle the copies are read in reverse; for YUV tiles whose chroma and luma
   triangles disagree (SWAP-BA) blue and alpha come from the opposite tap"
  (declare (type rdp rdp) (type u8 upperrg swap-ba))
  (let* ((px (rdp-px rdp)) (qa (px-qa px)) (qc (px-qc px)) (tp (px-tp px))
         (ia (on (other-bit rdp 46))))
    (dotimes (k 4)
      (setf (aref qc k) (tmem-word rdp (logior #x400 (logand (logxor (aref qa k) (if (on upperrg) 3 0)) #x3FF)))))
    (dotimes (k 4)
      (let ((v (aref qc k)) (w (aref qc (if (on swap-ba) (- 3 k) k))))
        (if ia
            (set-colour tp (* 4 k) (ash v -8) (ash v -8) (ash w -8) (logand w #xFF))
            (set-colour tp (* 4 k) (expand5 (ldb (byte 5 11) v)) (expand5 (ldb (byte 5 6) v))
                        (expand5 (ldb (byte 5 1) w)) (if (logbitp 0 w) #xFF 0)))))
    nil))

(defun fetch-quad (rdp tile s0 sdiff t0 tdiff upper upperrg)
  "the four texels around a point into PX-TP: (S0, T0), a step right, one down, and both; a
   step is SDIFF, TDIFF texels, which the wrap and mirror set"
  (declare (type rdp rdp) (type u8 tile upper upperrg) (type s32 s0 sdiff t0 tdiff))
  (let* ((px (rdp-px rdp)) (qa (px-qa px)) (tp (px-tp px))
         (yuv (= (tile-format rdp tile) +fmt-yuv+))
         (swap (bool (/= upper upperrg))))
    (if (not (on (other-bit rdp 45)))
        ;; point sampling through a palette: the four copies of one entry
        (let ((a (ash (tlut-index rdp tile (row-base rdp tile t0) (logand t0 1) s0) 2)))
          (dotimes (k 4) (setf (aref qa k) (logior a k)))
          (tlut-colours rdp upperrg swap))
        (let* ((ta (logand t0 #xFF)) (tb (+ ta tdiff))
               (r0 (row-base rdp tile ta)) (o0 (logand ta 1))
               (r2 (row-base rdp tile tb)) (o2 (logand tb 1)))
          (if (on (other-bit rdp 47))
              (let ((s1 (+ s0 (if yuv (* sdiff 2) sdiff))))
                (setf (aref qa 0) (ash (tlut-index rdp tile r0 o0 s0) 2)
                      (aref qa 1) (logior (ash (tlut-index rdp tile r0 o0 s1) 2) 1)
                      (aref qa 2) (logior (ash (tlut-index rdp tile r2 o2 s0) 2) 2)
                      (aref qa 3) (logior (ash (tlut-index rdp tile r2 o2 s1) 2) 3))
                (tlut-colours rdp upperrg swap))
              (let* ((s1 (+ s0 sdiff)) (s1-uv (if yuv (+ s1 sdiff) s1)))
                (fetch-plain rdp tile r0 o0 s0 s0 0)
                (fetch-plain rdp tile r0 o0 s1 s1-uv 4)
                (fetch-plain rdp tile r2 o2 s0 s0 8)
                (fetch-plain rdp tile r2 o2 s1 s1-uv 12)
                (when (and yuv (<= (aref (rdp-t-size rdp) tile) +siz-8+) (on swap))
                  (dotimes (k 2)
                    (let ((b (aref tp (+ (* 4 k) 2))) (o (* 4 (- 3 k))))
                      (setf (aref tp (+ (* 4 k) 2)) (aref tp (+ o 2))
                            (aref tp (+ (* 4 k) 3)) (aref tp (+ o 2))
                            (aref tp (+ o 2)) b (aref tp (+ o 3)) b))))))))
    nil))

(defun fetch-point (rdp tile s tt palette off)
  "a single texel as point sampling sees it, to the texel scratch (PX-TP) at OFF"
  (declare (type rdp rdp) (type u8 tile palette) (type s32 s tt off))
  (let ((dst (px-tp (rdp-px rdp))))
   (if (on palette)
      (let* ((a (ash (tlut-index rdp tile (row-base rdp tile tt) (logand tt 1) s) 2))
             (v (tmem-word rdp (logior #x400 (logand a #x3FF)))))
        (if (on (other-bit rdp 46))
            (set-colour dst off (ash v -8) (ash v -8) (ash v -8) (logand v #xFF))
            (set-colour dst off (expand5 (ldb (byte 5 11) v)) (expand5 (ldb (byte 5 6) v))
                        (expand5 (ldb (byte 5 1) v)) (if (logbitp 0 v) #xFF 0))))
      (let ((r (logand tt #xFF)))
        (fetch-plain rdp tile (row-base rdp tile r) (logand r 1) s s off))))
  nil)

;;; ---- coordinates ----------------------------------------------------------------------------

(defmacro shift-coord (v shift)
  "a tile's shift: right by up to ten bits, or left by sixteen less the amount"
  `(let ((x ,v) (sh ,shift))
     (if (< sh 11) (ash (sext 16 x) (- sh)) (sext 16 (ash x (- 16 sh))))))

(defmacro clamp-coord (v frac clamp beyond lo hi)
  "one coordinate (10.5, tile-relative) clamped to the tile, its fraction dropped; FRAC (a
   variable) is set to 0 where the clamp holds it"
  `(let ((x ,v))
     (cond ((not ,clamp) (ash x -5))
           (,beyond (setq ,frac 0) (logand (- (ash ,hi -2) (ash ,lo -2)) #x3FF))
           ((logbitp 16 x) (setq ,frac 0) 0)
           (t (ash x -5)))))

(defmacro mask-coord (v diff mask mirror is-t)
  "one coordinate wrapped or mirrored; DIFF (a variable) is how far its next neighbour is: none
   at a mirror's seam, back to the start where it wraps (in T, which addresses 256 rows, that
   many back modulo 256)"
  `(let ((x ,v) (mk ,mask))
     (setq ,diff 1)
     (if (= mk 0)
         x
         (let ((m (min mk 10)) (bits (logand (ash #xFFFF (- mk 16)) #x3FF)))
           (if (on ,mirror)
               (let ((wr (logand (ash x (- m)) 1)))
                 (setq x (logand (logxor x (- wr)) bits))
                 (setq ,diff (if (= (logand (- x wr) bits) bits) 0 (- 1 (ash wr 1))))
                 x)
               (progn
                 (setq x (logand x bits))
                 (when (= x bits) (setq ,diff (if ,is-t (- (logand x #xFF)) (- x))))
                 x))))))

;;; ---- the texture unit -----------------------------------------------------------------------

(defmacro bilerp3 (tp ch sfrac tfrac upper center)
  "the three-tap blend of channel CH from the corner nearer the point towards its two
   neighbours, or the four-tap average at the exact centre"
  `(let ((t0 (aref ,tp ,ch)) (t1 (aref ,tp (+ 4 ,ch))) (t2 (aref ,tp (+ 8 ,ch))) (t3 (aref ,tp (+ 12 ,ch))))
     (cond (,center (+ t3 (ash (+ (ash (+ t1 t2) 6) (- (ash t3 7)) (ash (+ (lognot t3) t0) 6) #xC0) -8)))
           (,upper (+ t3 (ash (+ (* (- #x20 ,sfrac) (- t2 t3)) (* (- #x20 ,tfrac) (- t1 t3)) #x10) -5)))
           (t (+ t0 (ash (+ (* ,sfrac (- t1 t0)) (* ,tfrac (- t2 t0)) #x10) -5))))))

(defmacro bilerp-prev (tp ch pr pg pb upper center)
  "the same blend with the previous cycle's texel as the weights"
  `(let ((t0 (aref ,tp ,ch)) (t1 (aref ,tp (+ 4 ,ch))) (t2 (aref ,tp (+ 8 ,ch))) (t3 (aref ,tp (+ 12 ,ch))))
     (cond (,center (+ ,pb (ash (+ (* ,pr (- t2 t3)) (* ,pg (- t1 t3)) (ash (+ (lognot t3) t0) 6) #xC0) -8)))
           (,upper (+ ,pb (ash (+ (* ,pr (- t2 t3)) (* ,pg (- t1 t3)) #x80) -8)))
           (t (+ ,pb (ash (+ (* ,pr (- t1 t0)) (* ,pg (- t2 t0)) #x80) -8))))))

(defun tex-pipeline (rdp tile-index s tt cycle prev dst)
  "one cycle of the texture unit for tile TILE-INDEX at (S, TT), both s10.5: shift, the tile's
   offset, clamp, mirror and mask, then the filter or the colour convert unit; nine bits a
   channel into the colour bank at DST. CYCLE picks which filter enable applies; PREV is the
   bank place of the first cycle's texel, which the second can run through the convert unit
   (convert one). The convert unit: R = Y + K0 V, G = Y + K1 U + K2 V, B = Y + K3 U, with
   K' = 2K + 1 as 8.8 fractions."
  (declare (type rdp rdp) (type u8 tile-index cycle) (type s32 s tt) (type u8 prev dst))
  (let* ((tile (logand tile-index 7))
         (px (rdp-px rdp)) (cc (px-cc px)) (tp (px-tp px)) (o (* 4 dst)) (po (* 4 prev))
         (bilerp (on (other-bit rdp (if (on cycle) 42 43))))
         (convert (and (on (other-bit rdp 41)) (on cycle)))
         (sample-quad (on (other-bit rdp 45))) (palette (on (other-bit rdp 47))) (mid (on (other-bit rdp 44)))
         (kv (rdp-convert rdp))
         (k0 (+ (* (sign9 (aref kv 0)) 2) 1)) (k1 (+ (* (sign9 (aref kv 1)) 2) 1))
         (k2 (+ (* (sign9 (aref kv 2)) 2) 1)) (k3 (+ (* (sign9 (aref kv 3)) 2) 1))
         (sl (aref (rdp-t-sl rdp) tile)) (tl (aref (rdp-t-tl rdp) tile))
         (sh (aref (rdp-t-sh rdp) tile)) (th (aref (rdp-t-th rdp) tile))
         (mask-s (aref (rdp-t-mask-s rdp) tile)) (mask-t (aref (rdp-t-mask-t rdp) tile))
         (ss (shift-coord s (aref (rdp-t-shift-s rdp) tile)))
         (st (shift-coord tt (aref (rdp-t-shift-t rdp) tile)))
         (beyond-s (>= (ash ss -3) sh)) (beyond-t (>= (ash st -3) th))
         (clamp-s (or (on (aref (rdp-t-clamp-s rdp) tile)) (= mask-s 0)))
         (clamp-t (or (on (aref (rdp-t-clamp-t rdp) tile)) (= mask-t 0)))
         (sdiff 1) (tdiff 1))
    (declare (type s32 ss st sdiff tdiff))
    (setq ss (- ss (ash sl 3)) st (- st (ash tl 3)))
    (if (and (not sample-quad) (not palette))
        ;; point sampling
        (let* ((unused 0)
               (si (mask-coord (clamp-coord ss unused clamp-s beyond-s sl sh) sdiff mask-s
                               (aref (rdp-t-mirror-s rdp) tile) nil))
               (ti (mask-coord (clamp-coord st unused clamp-t beyond-t tl th) tdiff mask-t
                               (aref (rdp-t-mirror-t rdp) tile) t)))
          (declare (type s32 unused))
          (cond ((and bilerp convert)
                 (splat cc o (aref cc (+ po 2))))
                (bilerp
                 (fetch-point rdp tile si ti 0 0)
                 (setf (aref cc o) (logand (aref tp 0) #x1FF)
                       (aref cc (+ o 1)) (logand (aref tp 1) #x1FF)
                       (aref cc (+ o 2)) (aref tp 2) (aref cc (+ o 3)) (aref tp 3)))
                (t
                 (if convert
                     (set-colour tp 0 (sign9 (aref cc po)) (sign9 (aref cc (+ po 1))) (sign9 (aref cc (+ po 2)))
                                 (aref cc (+ po 3)))
                     (fetch-point rdp tile si ti 0 0))
                 (let ((r (aref tp 0)) (g (aref tp 1)) (b (aref tp 2)))
                   (set-colour cc o
                               (logand (+ b (ash (+ (* k0 g) #x80) -8)) #x1FF)
                               (logand (+ b (ash (+ (* k1 r) (* k2 g) #x80) -8)) #x1FF)
                               (logand (+ b (ash (+ (* k3 r) #x80) -8)) #x1FF)
                               (logand b #x1FF))))))
        (let* ((sfrac (logand ss #x1F)) (tfrac (logand st #x1F))
               (si (clamp-coord ss sfrac clamp-s beyond-s sl sh))
               (ti (clamp-coord st tfrac clamp-t beyond-t tl th)))
          (declare (type s32 sfrac tfrac si ti))
          (setq si (mask-coord si sdiff mask-s (aref (rdp-t-mirror-s rdp) tile) nil)
                ti (mask-coord ti tdiff mask-t (aref (rdp-t-mirror-t rdp) tile) t))
          (let* ((upper (bool (logbitp 5 (+ sfrac tfrac))))
                 (yuv (= (tile-format rdp tile) +fmt-yuv+))
                 (sfracrg (if yuv (logior (ash sfrac -1) (ash (logand si 1) 4)) sfrac))
                 (upperrg (if yuv (bool (logbitp 5 (+ sfracrg tfrac))) upper))
                 (center (and mid (= sfrac #x10) (= tfrac #x10)))
                 (centerrg (and mid (= sfracrg #x10) (= tfrac #x10))))
            (if (or bilerp (not convert))
                (fetch-quad rdp tile si sdiff ti tdiff upper upperrg)
                (progn
                  (dotimes (k 16) (setf (aref tp k) 0))
                  (set-colour tp 0 (sign9 (aref cc po)) (sign9 (aref cc (+ po 1))) (sign9 (aref cc (+ po 2)))
                              (aref cc (+ po 3)))
                  (set-colour tp 12 (sign9 (aref cc po)) (sign9 (aref cc (+ po 1))) (sign9 (aref cc (+ po 2)))
                              (aref cc (+ po 3)))))
            (cond ((and bilerp (not convert))
                   (dotimes (ch 2)
                     (setf (aref cc (+ o ch)) (bilerp3 tp ch sfracrg tfrac (on upperrg) centerrg)))
                   (loop for ch from 2 below 4 do
                     (setf (aref cc (+ o ch)) (bilerp3 tp ch sfrac tfrac (on upper) center))))
                  (bilerp
                   (let ((pr (sign9 (aref cc po))) (pg (sign9 (aref cc (+ po 1)))) (pb (sign9 (aref cc (+ po 2)))))
                     (dotimes (ch 2)
                       (setf (aref cc (+ o ch)) (bilerp-prev tp ch pr pg pb (on upperrg) centerrg)))
                     (loop for ch from 2 below 4 do
                       (setf (aref cc (+ o ch)) (bilerp-prev tp ch pr pg pb (on upper) center)))))
                  (t
                   ;; luma from the corner of the luma triangle, chroma from the chroma triangle's
                   (let* ((yo (if (on upper) 12 0)) (uo (if (on upperrg) 12 0))
                          (y (aref tp (+ yo 2))) (u (aref tp uo)) (v (aref tp (+ uo 1))))
                     (set-colour cc o (+ y (ash (+ (* k0 v) #x80) -8)) (+ y (ash (+ (* k1 u) (* k2 v) #x80) -8))
                                 (+ y (ash (+ (* k3 u) #x80) -8)) y))))
            (dotimes (k 4)
              (setf (aref cc (+ o k)) (logand (aref cc (+ o k)) #x1FF))))))
    nil))

(defun tex-copy (rdp tile-index s tt k off)
  "copy mode's texel for (S, TT): as stored (through the palette if there is one); the chip
   copies four pixels a step from the four 16-bit words at (S, TT) on, K the pixel of the step.
   8-bit texels come out as the hardware has them: s, s + 2, then the even texels of the words
   holding s + 2 and s + 3"
  (declare (type rdp rdp) (type u8 tile-index k) (type s32 s tt off))
  (let* ((tile (logand tile-index 7)) (palette (other-bit rdp 47))
         (ss (ash (- (shift-coord s (aref (rdp-t-shift-s rdp) tile)) (ash (aref (rdp-t-sl rdp) tile) 3)) -5))
         (st (ash (- (shift-coord tt (aref (rdp-t-shift-t rdp) tile)) (ash (aref (rdp-t-tl rdp) tile) 3)) -5))
         (diff 0))
    (declare (type s32 ss st diff))
    (if (and (= (aref (rdp-t-size rdp) tile) +siz-8+) (not (on palette)))
        (progn
          (setq ss (+ ss (case (logand k 3) (0 0) (1 2) (2 2) (t 3))))
          (when (logbitp 1 k) (setq ss (logand ss (lognot 1)))))
        (setq ss (+ ss (logand k 3))))
    (let ((si (mask-coord ss diff (aref (rdp-t-mask-s rdp) tile) (aref (rdp-t-mirror-s rdp) tile) nil))
          (ti (mask-coord st diff (aref (rdp-t-mask-t rdp) tile) (aref (rdp-t-mirror-t rdp) tile) t)))
      (fetch-point rdp tile si ti palette off))))
