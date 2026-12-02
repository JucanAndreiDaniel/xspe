;;;; png.lisp - PNG images (ISO/IEC 15948) decoded guest to guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (png-parse src n head) reads the chunks of the PNG file of N bytes at
;;;; guest SRC, up to the first IDAT when HEAD is 1, and sets the *png-...*
;;;; globals: the header, the palette and transparency, the chunks seen.
;;;; (png-raw-size) is then the size of its scanlines once inflated, and
;;;; (png-decode src n idat raw dst pitch argb fixed alpha flip) gathers the
;;;; IDAT data at IDAT, inflates it to RAW (inflate.lisp), undoes the
;;;; filters and writes each pixel as 8-bit RGBA (ARGB when ARGB is 1),
;;;; PITCH bytes a row, at DST; the last row first when FLIP is 1, and every
;;;; alpha ALPHA when FIXED is 1.
;;;;
;;;; Every colour type and depth, the five filters and Adam7 interlacing are
;;;; read. A 16-bit sample keeps its high byte; a 1, 2 or 4-bit grey level is
;;;; scaled to 8 bits. Alpha comes from the alpha channel, or from tRNS (the
;;;; palette's alphas; the one transparent grey or colour), or is opaque.
;;;;
;;;; A malformed file is FMT-E-FORMAT (FMT-E-INFLATE for its zlib stream),
;;;; with a "png:" line that says what was found. As libpng does, a problem
;;;; in an ancillary chunk (a bad CRC, a tRNS that does not fit the image)
;;;; ignores the chunk, said when the whole file is read (HEAD 0); one in a
;;;; critical chunk is an error.

(in-package :lib)

;;; ---- what PNG-PARSE found ---------------------------------------------------------------

(declaim (type u32 *png-width* *png-height* *png-plte* *png-plte-n* *png-trns* *png-trns-n*
               *png-idat-size* *png-chunks-head* *png-chunks* *png-text* *png-unknown*)
         (type u8 *png-depth* *png-ctype* *png-interlace*))
(defparameter *png-width* 0)
(defparameter *png-height* 0)
(defparameter *png-depth* 0)          ; bits a sample: 1 2 4 8 16
(defparameter *png-ctype* 0)          ; 0 grey, 2 RGB, 3 palette, 4 grey+alpha, 6 RGBA
(defparameter *png-interlace* 0)      ; 0 none, 1 Adam7
(defparameter *png-plte* 0)           ; PLTE's data (RGB entries), 0 when none
(defparameter *png-plte-n* 0)         ; its entries
(defparameter *png-trns* 0)           ; tRNS's data, 0 when none
(defparameter *png-trns-n* 0)         ; its bytes
(defparameter *png-idat-size* 0)      ; the bytes of every IDAT together
(defparameter *png-chunks-head* 0)    ; PNG-CHUNK-* bits of the chunks before the first IDAT
(defparameter *png-chunks* 0)         ; ... of every chunk
(defparameter *png-text* 0)           ; tEXt, zTXt and iTXt chunks
(defparameter *png-unknown* 0)        ; ancillary chunks of a type not known here

;; a chunk's bit in *PNG-CHUNKS* (the order cellPngDec reports them in)
(defconstant png-chunk-idat 15)

(defconstant png-ihdr #x49484452)
(defconstant png-plte #x504C5445)
(defconstant png-idat #x49444154)
(defconstant png-iend #x49454E44)
(defconstant png-trns #x74524E53)

(defun png-chunk-bit (type)
  "the PNG-CHUNKS bit of an ancillary chunk TYPE known here, 16 for tEXt,
   zTXt and iTXt, 17 for one not known"
  (declare (type u32 type))
  (case type
    (#x67414D41 0) (#x73424954 1) (#x6348524D 2) (#x504C5445 3) (#x74524E53 4)  ; gAMA sBIT cHRM PLTE tRNS
    (#x624B4744 5) (#x68495354 6) (#x70485973 7) (#x6F464673 8) (#x74494D45 9)  ; bKGD hIST pHYs oFFs tIME
    (#x7043414C 10) (#x73524742 11) (#x69434350 12) (#x73504C54 13)              ; pCAL sRGB iCCP sPLT
    (#x7343414C 14)                                                              ; sCAL
    ((#x74455874 #x7A545874 #x69545874) 16)                                      ; tEXt zTXt iTXt
    (t 17)))

(defmacro png-fail (code &rest items)
  `(progn (say 0 "png: " ,@items) ,code))

(defun png-crc (ea n)
  "the CRC-32 (ISO 3309, as PNG uses it) of the N bytes at EA"
  (declare (type u32 ea n))
  (let ((c #xFFFFFFFF))
    (declare (type u32 c))
    (dotimes (i n)
      (setq c (logxor c (mem-read 8 (+ ea i))))
      (dotimes (k 8)
        (setq c (if (logbitp 0 c) (logxor (ash c -1) #xEDB88320) (ash c -1)))))
    (logxor c #xFFFFFFFF)))

(defun png-channels ()
  (case *png-ctype* (0 1) (2 3) (3 1) (4 2) (t 4)))

(defun png-depth-ok (ctype depth)
  "T when DEPTH is one PNG allows for colour type CTYPE"
  (declare (type u8 ctype depth))
  (case ctype
    (0 (or (= depth 1) (= depth 2) (= depth 4) (= depth 8) (= depth 16)))
    (3 (or (= depth 1) (= depth 2) (= depth 4) (= depth 8)))
    ((2 4 6) (or (= depth 8) (= depth 16)))
    (t nil)))

;;; ---- the chunks ------------------------------------------------------------------------------

(defun png-ihdr (d len)
  "the IHDR chunk's LEN bytes at D -> FMT-OK, or an error"
  (declare (type u32 d len))
  (if (/= len 13)
      (png-fail fmt-e-format "IHDR holds " (udec len) " bytes, not 13")
      (let ((w (mem-read 32 d)) (h (mem-read 32 (+ d 4)))
            (depth (mem-read 8 (+ d 8))) (ctype (mem-read 8 (+ d 9)))
            (comp (mem-read 8 (+ d 10))) (filter (mem-read 8 (+ d 11))) (lace (mem-read 8 (+ d 12))))
        (setq *png-width* w *png-height* h *png-depth* depth *png-ctype* ctype *png-interlace* lace)
        (cond ((or (= w 0) (= h 0) (> w #x7FFFFFFF) (> h #x7FFFFFFF))
               (png-fail fmt-e-format "IHDR's size " (udec w) "x" (udec h) " is not from 1 to 2^31-1"))
              ((not (png-depth-ok ctype depth))
               (png-fail fmt-e-format "IHDR's colour type " (udec ctype) " with depth " (udec depth)
                         " is not a PNG combination"))
              ((/= comp 0) (png-fail fmt-e-format "IHDR's compression method " (udec comp) " is not 0"))
              ((/= filter 0) (png-fail fmt-e-format "IHDR's filter method " (udec filter) " is not 0"))
              ((> lace 1) (png-fail fmt-e-format "IHDR's interlace method " (udec lace) " is not 0 or 1"))
              (t fmt-ok)))))

(defun png-plte-chunk (d len)
  "PLTE's LEN bytes at D -> FMT-OK, or an error"
  (declare (type u32 d len))
  (let ((n (floor len 3)))
    (cond ((/= *png-plte* 0) (png-fail fmt-e-format "a second PLTE"))
          ((or (= *png-ctype* 0) (= *png-ctype* 4))
           (png-fail fmt-e-format "PLTE in a grey image (colour type " (udec *png-ctype*) ")"))
          ((or (/= (* n 3) len) (= n 0) (> n 256))
           (png-fail fmt-e-format "PLTE holds " (udec len) " bytes, not 1 to 256 RGB entries"))
          ((and (= *png-ctype* 3) (> n (ash 1 *png-depth*)))
           (png-fail fmt-e-format "PLTE has " (udec n) " entries, a depth-" (udec *png-depth*)
                     " index reaches " (udec (ash 1 *png-depth*))))
          (t (setq *png-plte* d *png-plte-n* n) fmt-ok))))

(defun png-trns-chunk (d head len)
  "tRNS's LEN bytes at D: kept when they fit the image, else ignored (and
   printed when HEAD is 0, the whole file's reading)"
  (declare (type u32 d len) (type (unsigned-byte 1) head))
  (let ((want (case *png-ctype* (0 2) (2 6) (3 *png-plte-n*) (t 0))))
    (cond ((and (/= head 0) (or (= *png-ctype* 4) (= *png-ctype* 6) (= *png-plte* 0)
                                (and (= *png-ctype* 3) (> len want))
                                (and (/= *png-ctype* 3) (/= len want))))
           nil)
          ((or (= *png-ctype* 4) (= *png-ctype* 6))
           (say 0 "png: tRNS in an image with an alpha channel (colour type " (udec *png-ctype*)
                "): ignored"))
          ((and (= *png-ctype* 3) (= *png-plte* 0))
           (say 0 "png: tRNS before PLTE: ignored"))
          ((and (= *png-ctype* 3) (> len want))
           (say 0 "png: tRNS holds " (udec len) " bytes, PLTE has " (udec want) " entries: ignored"))
          ((and (/= *png-ctype* 3) (/= len want))
           (say 0 "png: tRNS holds " (udec len) " bytes, colour type " (udec *png-ctype*) " takes "
                (udec want) ": ignored"))
          (t (setq *png-trns* d *png-trns-n* len
                   *png-chunks* (logior *png-chunks* (ash 1 4)))))))

(defun png-parse (src n head)
  "read the PNG file of N bytes at SRC, up to its first IDAT when HEAD is 1
   -> FMT-OK, or FMT-E-FORMAT after printing why"
  (declare (type u32 src n) (type (unsigned-byte 1) head))
  (setq *png-width* 0 *png-height* 0 *png-plte* 0 *png-plte-n* 0
        *png-trns* 0 *png-trns-n* 0 *png-idat-size* 0 *png-chunks-head* 0 *png-chunks* 0
        *png-text* 0 *png-unknown* 0)
  (when (or (< n 8) (/= (mem-read 32 src) #x89504E47) (/= (mem-read 32 (+ src 4)) #x0D0A1A0A))
    (return-from png-parse (png-fail fmt-e-format "no PNG signature in the " (udec n) " bytes")))
  (let ((pos 8) (idats 0) (seen-ihdr 0))
    (declare (type u32 pos) (type (unsigned-byte 2) idats) (type (unsigned-byte 1) seen-ihdr))
    ;; IDATS: 0 none yet, 1 in the IDAT run, 2 past it
    (loop
      (when (> (+ pos 12) n)
        (return (png-fail fmt-e-format "the file ends at byte " (udec n) " with no IEND")))
      (let* ((len (mem-read 32 (+ src pos))) (tea (+ src pos 4)) (type (mem-read 32 tea))
             (d (+ tea 4)) (critical (= (logand (ash type -24) #x20) 0)))
        (when (or (> len #x7FFFFFFF) (> len (- n (+ pos 12))))
          (return (png-fail fmt-e-format "chunk " (text tea 4) " at byte " (udec pos) " holds "
                            (udec len) " bytes, the file has " (udec (- n (+ pos 12))) " left")))
        (when (and (= seen-ihdr 0) (/= type png-ihdr))
          (return (png-fail fmt-e-format "the first chunk is " (text tea 4) ", not IHDR")))
        (when (and (= idats 1) (/= type png-idat)) (setq idats 2))
        (let ((stored (mem-read 32 (+ d len))) (crc (png-crc tea (+ len 4))) (r fmt-ok))
          (declare (type (signed-byte 32) r))
          (cond
            ((and (/= stored crc) critical)
             (setq r (png-fail fmt-e-format "chunk " (text tea 4) " at byte " (udec pos)
                               " has CRC " (hex stored 8) ", its bytes give " (hex crc 8))))
            ((/= stored crc)
             (when (= head 0)
               (say 0 "png: chunk " (text tea 4) " at byte " (udec pos) " has CRC " (hex stored 8)
                  ", its bytes give " (hex crc 8) ": ignored")))
            ((= type png-ihdr)
             (setq r (if (= seen-ihdr 1) (png-fail fmt-e-format "a second IHDR") (png-ihdr d len))
                   seen-ihdr 1))
            ((= type png-iend)
             (return (if (= idats 0) (png-fail fmt-e-format "IEND before any IDAT") fmt-ok)))
            ((= type png-idat)
             (cond ((= idats 2)
                    (setq r (png-fail fmt-e-format "an IDAT at byte " (udec pos)
                                      " after other chunks followed the IDATs")))
                   ((and (= *png-ctype* 3) (= *png-plte* 0))
                    (setq r (png-fail fmt-e-format "a palette image with no PLTE before its IDAT")))
                   (t
                    (when (= idats 0)
                      (setq idats 1
                            *png-chunks* (logior *png-chunks* (ash 1 png-chunk-idat))
                            *png-chunks-head* *png-chunks*)
                      (when (= head 1) (return fmt-ok)))
                    (setq *png-idat-size* (+ *png-idat-size* len)))))
            ((= type png-plte)
             (if (/= idats 0)
                 (setq r (png-fail fmt-e-format "PLTE after IDAT"))
                 (progn (setq r (png-plte-chunk d len))
                        (when (= r fmt-ok) (setq *png-chunks* (logior *png-chunks* (ash 1 3)))))))
            (critical
             (setq r (png-fail fmt-e-format "unknown critical chunk " (text tea 4) " at byte "
                               (udec pos))))
            ((= type png-trns)
             (cond ((/= idats 0) (say 0 "png: tRNS after IDAT: ignored"))
                   (t (png-trns-chunk d head len))))
            (t
             (let ((bit (png-chunk-bit type)))
               (cond ((= bit 16) (setq *png-text* (+ *png-text* 1)))
                     ((= bit 17) (setq *png-unknown* (+ *png-unknown* 1)))
                     (t (setq *png-chunks* (logior *png-chunks* (ash 1 bit))))))))
          (when (/= r fmt-ok) (return r))
          (setq pos (+ pos 12 len)))))))

;;; ---- the scanlines ------------------------------------------------------------------------

;; Adam7's passes 0..6: the first column and row, the steps; pass 7 is a
;; whole image that is not interlaced
(defun png-x0 (p) (declare (type u8 p)) (case p (1 4) (3 2) (5 1) (t 0)))
(defun png-y0 (p) (declare (type u8 p)) (case p (2 4) (4 2) (6 1) (t 0)))
(defun png-dx (p) (declare (type u8 p)) (case p ((0 1) 8) ((2 3) 4) ((4 5) 2) (t 1)))
(defun png-dy (p) (declare (type u8 p)) (case p ((0 1 2) 8) ((3 4) 4) ((5 6) 2) (t 1)))

(defun png-span (size start step)
  "the columns (rows) of a pass that starts at START and steps by STEP"
  (declare (type u32 size) (type u8 start step))
  (if (> size start) (floor (+ (- size start) (- step 1)) step) 0))

(defun png-row-bytes (w)
  "the bytes of a row of W pixels, its filter byte not counted"
  (declare (type u32 w))
  (floor (+ (* w (png-channels) *png-depth*) 7) 8))

(defconstant png-side-max #xFFFFFF)

(defun png-raw-size ()
  "the bytes of the parsed image's scanlines, filter bytes counted; 2^32,
   more than guest memory holds, for a side past PNG-SIDE-MAX pixels"
  (when (or (> *png-width* png-side-max) (> *png-height* png-side-max))
    (return-from png-raw-size #x100000000))
  (let ((n 0) (first (if (= *png-interlace* 1) 0 7)) (last (if (= *png-interlace* 1) 6 7)))
    (declare (type u64 n) (type u8 first last))
    (loop for p from first to last do
      (let ((w (png-span *png-width* (png-x0 p) (png-dx p)))
            (h (png-span *png-height* (png-y0 p) (png-dy p))))
        (when (and (> w 0) (> h 0))
          (setq n (+ n (* h (+ 1 (png-row-bytes w))))))))
    n))

(defun png-paeth (a b c)
  (declare (type u8 a b c))
  (let* ((p (- (+ a b) c)) (pa (abs (- p a))) (pb (abs (- p b))) (pc (abs (- p c))))
    (cond ((and (<= pa pb) (<= pa pc)) a)
          ((<= pb pc) b)
          (t c))))

(defun png-unfilter (row prev rb fb)
  "undo the filter of the row at ROW (its filter type, then RB bytes) in
   place; PREV is the previous row's first byte, 0 for the first row; FB the
   bytes of a pixel (at least 1) -> the filter type, 5 or more not one"
  (declare (type u32 row prev rb) (type u8 fb))
  (let ((f (mem-read 8 row)) (x (+ row 1)))
    (declare (type u32 x))
    (dotimes (i rb)
      (let ((a (if (>= i fb) (mem-read 8 (- (+ x i) fb)) 0))
            (b (if (/= prev 0) (mem-read 8 (+ prev i)) 0))
            (c (if (and (/= prev 0) (>= i fb)) (mem-read 8 (- (+ prev i) fb)) 0))
            (v (mem-read 8 (+ x i))))
        (case f
          (1 (mem-write 8 (+ x i) (logand (+ v a) #xFF)))
          (2 (mem-write 8 (+ x i) (logand (+ v b) #xFF)))
          (3 (mem-write 8 (+ x i) (logand (+ v (ash (+ a b) -1)) #xFF)))
          (4 (mem-write 8 (+ x i) (logand (+ v (png-paeth a b c)) #xFF)))
          (t nil))))
    f))

(defun png-sample (d i k)
  "sample K of pixel I in the unfiltered row at D, at the image's depth"
  (declare (type u32 d i) (type u8 k))
  (case *png-depth*
    (16 (mem-read 16 (+ d (* 2 (+ (* i (png-channels)) k)))))
    (8 (mem-read 8 (+ d (+ (* i (png-channels)) k))))
    ;; below 8 bits: one channel, the first pixel in a byte's high bits
    (t (let* ((bit (* i *png-depth*)) (byte (mem-read 8 (+ d (ash bit -3))))
              (shift (- 8 *png-depth* (logand bit 7))))
         (declare (type u8 shift))
         (logand (ash byte (- shift)) (- (ash 1 *png-depth*) 1))))))

(defun png-level (v)
  "a sample at the image's depth as 8 bits"
  (declare (type u32 v))
  (case *png-depth* (16 (ash v -8)) (8 v) (4 (* v 17)) (2 (* v 85)) (t (* v 255))))

(defun png-pixel (d i)
  "pixel I of the unfiltered row at D as #xRRGGBBAA (a palette index is
   below *PNG-PLTE-N*)"
  (declare (type u32 d i))
  (case *png-ctype*
    (0 (let* ((g (png-sample d i 0)) (l (png-level g))
              (a (if (and (= *png-trns-n* 2) (= g (mem-read 16 *png-trns*))) 0 255)))
         (logior (* l #x01010100) a)))
    (2 (let* ((r (png-sample d i 0)) (g (png-sample d i 1)) (b (png-sample d i 2))
              (a (if (and (= *png-trns-n* 6) (= r (mem-read 16 *png-trns*))
                          (= g (mem-read 16 (+ *png-trns* 2))) (= b (mem-read 16 (+ *png-trns* 4))))
                     0 255)))
         (logior (ash (png-level r) 24) (ash (png-level g) 16) (ash (png-level b) 8) a)))
    (3 (let* ((x (png-sample d i 0)) (e (+ *png-plte* (* 3 x))))
         (logior (ash (mem-read 8 e) 24) (ash (mem-read 8 (+ e 1)) 16) (ash (mem-read 8 (+ e 2)) 8)
                 (if (< x *png-trns-n*) (mem-read 8 (+ *png-trns* x)) 255))))
    (4 (let ((l (png-level (png-sample d i 0))))
         (logior (* l #x01010100) (png-level (png-sample d i 1)))))
    (t (logior (ash (png-level (png-sample d i 0)) 24) (ash (png-level (png-sample d i 1)) 16)
               (ash (png-level (png-sample d i 2)) 8) (png-level (png-sample d i 3))))))

(defun png-gather (src n idat)
  "copy the data of every IDAT of the parsed file at SRC to IDAT, in order"
  (declare (type u32 src n idat))
  (let ((pos 8) (out idat))
    (declare (type u32 pos out))
    (loop while (<= (+ pos 12) n) do
      (let ((len (mem-read 32 (+ src pos))) (type (mem-read 32 (+ src pos 4))))
        (when (= type png-iend) (return nil))
        (when (= type png-idat)
          (guest-move out (+ src pos 8) len)
          (setq out (+ out len)))
        (setq pos (+ pos 12 len))))))

(defun png-decode (src n idat raw dst pitch argb fixed alpha flip)
  "decode the file PNG-PARSE read whole at SRC (N bytes): its IDAT data
   gathered at IDAT (*PNG-IDAT-SIZE* bytes), inflated at RAW (PNG-RAW-SIZE
   bytes), each pixel written at DST as 8-bit RGBA, or ARGB when ARGB is 1,
   a row every PITCH bytes, the last first when FLIP is 1, its alpha ALPHA
   when FIXED is 1 -> FMT-OK, or an error after printing why"
  (declare (type u32 src n idat raw dst pitch alpha) (type (unsigned-byte 1) argb fixed flip))
  (png-gather src n idat)
  (let* ((need (png-raw-size)) (got (zlib-inflate idat *png-idat-size* raw need)))
    (declare (type (signed-byte 64) got))
    (cond ((= got fmt-e-space)
           (return-from png-decode
             (png-fail fmt-e-inflate "the image data holds more than the " (udec need)
                       " bytes of scanlines a " (udec *png-width*) "x" (udec *png-height*) " image needs")))
          ((< got 0)
           (return-from png-decode
             (png-fail fmt-e-inflate "the " (udec *png-idat-size*) " bytes of image data are not a good"
                       " zlib stream (a bad code, a cut, or a wrong Adler-32)")))
          ((< got need)
           (return-from png-decode
             (png-fail fmt-e-inflate "the image data holds " (udec got) " bytes of scanlines, a "
                       (udec *png-width*) "x" (udec *png-height*) " image needs " (udec need))))))
  (let ((row raw) (fb (max 1 (floor (* (png-channels) *png-depth*) 8)))
        (first (if (= *png-interlace* 1) 0 7)) (last (if (= *png-interlace* 1) 6 7)))
    (declare (type u32 row) (type u8 fb first last))
    (loop for p from first to last do
      (let* ((w (png-span *png-width* (png-x0 p) (png-dx p)))
             (h (png-span *png-height* (png-y0 p) (png-dy p)))
             (rb (png-row-bytes w)) (prev 0))
        (declare (type u32 prev))
        (when (and (> w 0) (> h 0))
          (dotimes (j h)
            (let ((f (png-unfilter row prev rb fb))
                  (y (+ (png-y0 p) (* j (png-dy p)))))
              (when (and (> f 4) (= p 7))
                (return-from png-decode
                  (png-fail fmt-e-format "row " (udec j) " has filter type " (udec f) ", not 0 to 4")))
              (when (> f 4)
                (return-from png-decode
                  (png-fail fmt-e-format "row " (udec j) " of Adam7 pass " (udec (+ p 1)) " has filter type "
                            (udec f) ", not 0 to 4")))
              (let ((out (+ dst (* (if (= flip 1) (- *png-height* 1 y) y) pitch))))
                (dotimes (i w)
                  (when (and (= *png-ctype* 3) (>= (png-sample (+ row 1) i 0) *png-plte-n*))
                    (return-from png-decode
                      (png-fail fmt-e-format "palette index " (udec (png-sample (+ row 1) i 0))
                                " past PLTE's " (udec *png-plte-n*) " entries")))
                  (let ((v (png-pixel (+ row 1) i)))
                    (let* ((c (if (= fixed 1) (logior (logand v #xFFFFFF00) alpha) v))
                           (x (+ (png-x0 p) (* i (png-dx p)))))
                      (mem-write 32 (+ out (* 4 x))
                                 (if (= argb 1) (logior (ash (logand c #xFF) 24) (ash c -8)) c))))))
              (setq prev (+ row 1) row (+ row 1 rb))))))))
  fmt-ok)
