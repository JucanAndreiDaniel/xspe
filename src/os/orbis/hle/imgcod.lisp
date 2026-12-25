;;;; imgcod.lisp - libSceJpegDec, libSceJpegEnc, libScePngDec, libScePngEnc: still pictures in and out.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A decoder or encoder is the work memory the game gives to Create: a magic word at 0 (cleared by
;;;; Delete) and the create parameters after it; the handle is that memory. The headers are read as
;;;; data here (a JPEG's frame header, ITU T.81 B.2.2; a PNG's IHDR and chunks through src/lib/png.lisp).
;;;; The pixels come from the kit's decoders, none written for this file: a PNG from src/lib/png.lisp,
;;;; a JPEG from the build's media host (src/lib/media.lisp, MEDIA-JPEG), which a build without one
;;;; refuses (DECODE_ERROR, said once). A PNG is written with src/lib/deflate.lisp's zlib stream
;;;; (one block of the fixed codes, each row of filter type 0 unless one filter is forced), so its
;;;; bytes are not the console's. There is no JPEG encoder in the kit (CLAUDE.md: no codec written by
;;;; hand): an encode is refused with DATA_OVERFLOW and nothing written, said once.
;;;;
;;;; Facts from [KYTYPS5] src/libs/libJpegDec.cpp, libJpegEnc.cpp, libPngDec.cpp, libPngEnc.cpp: the
;;;; error codes, the structures' layouts and sizes, the checks of each call and their order, the
;;;; frame header's reading (the SOF kinds taken, the coefficient memory of a progressive frame,
;;;; the colour space and the suitable colour conversion), the down-scaling (each output pixel the
;;;; mean of its block), the Y8U8Y8V8 and Y8 forms (JFIF's luma and chroma, two pixels a pair), the
;;;; results ((width << 16) | height when both fit in 15 bits). The memory sizes are KytyPS5's
;;;; contexts': the console's are larger (*unverified*). No code taken.

(in-package :os.orbis)

;;; ---- JpegDec ------------------------------------------------------------------------------------------
;;; CreateParam {u32 this size (12), attribute (1 standard, 2 full sampling), max image width}
;;; ParseParam {jpeg *, u32 size #x8, u16 decode mode #xC (0 or 1 MJPEG), down scale #xE (1 2 4 8)}
;;; DecodeParam {jpeg * 0, image * 8, coefficients * #x10, u32 jpeg size #x18, image size #x1C,
;;;   coefficient size #x20, u16 mode #x24, down scale #x26, pixel format #x28 (0 RGBA, 1 BGRA,
;;;   10 Y8U8Y8V8, 11 Y8), alpha #x2A, u32 pitch #x2C}
;;; ImageInfo (36 bytes) {u32 width, height, u16 colour space #x8 (1 YCC, 2 grey), components #xA,
;;;   u8 ids[4] #xC, sampling[4] #x10, u32 coefficient size #x14, suitable attribute #x18, output
;;;   width #x1C, height #x20}

(defconstant +jpd-error-addr+ #x80650001)
(defconstant +jpd-error-size+ #x80650002)
(defconstant +jpd-error-param+ #x80650003)
(defconstant +jpd-error-handle+ #x80650004)
(defconstant +jpd-error-coef+ #x80650005)
(defconstant +jpd-error-work+ #x80650006)
(defconstant +jpd-error-data+ #x80650010)
(defconstant +jpd-error-unsupported+ #x80650011)
(defconstant +jpd-error-decode+ #x80650012)
(defconstant +jpd-magic+ #x4447504A)                   ; "JPGD"

(defun jpd-create-check (p)
  (declare (type u64 p))
  (cond ((= p 0) +jpd-error-addr+)
        ((/= (mem-read 32 p :le) 12) +jpd-error-size+)
        ((let ((a (mem-read 32 (+ p 4) :le)) (w (mem-read 32 (+ p 8) :le)))
           (or (and (/= a 1) (/= a 2)) (= w 0) (> w #xFFFF)))
         +jpd-error-param+)
        (t 0)))
(defun jpd-scale-ok (mode scale)
  (declare (type u64 mode scale))
  (and (<= mode 1) (or (= scale 1) (= scale 2) (= scale 4) (= scale 8))))

(defun jpd-parse (src n scale info)
  "the frame header of the N-byte JPEG at SRC into the ImageInfo at INFO -> 0 or the error"
  (declare (type u64 src n scale info))
  (if (or (< n 4) (/= (mem-read 8 src) #xFF) (/= (mem-read 8 (+ src 1)) #xD8))
      +jpd-error-data+
      (let ((off 2) (r 1))
        (declare (type u64 off r))
        (loop while (and (= r 1) (<= (+ off 4) n))
              do (let ((m (mem-read 8 (+ src off 1))))
                   (cond ((or (/= (mem-read 8 (+ src off)) #xFF) (= m #xDA) (= m #xD9)) (setq r +jpd-error-data+))
                         ((= m #xFF) (setq off (+ off 1)))
                         (t (let ((len (mem-read 16 (+ src off 2) :be)) (seg (+ src off 4)))
                              (cond ((or (< len 2) (> (+ off 2 len) n)) (setq r +jpd-error-data+))
                                    (t (setq off (+ off 2 len))
                                       (unless (or (< m #xC0) (> m #xCF) (= m #xC4) (= m #xC8) (= m #xCC))
                                         (setq r (jpd-frame m seg len scale info))))))))))
        (if (= r 1) +jpd-error-data+ r))))

(defun jpd-frame (m seg len scale info)
  "a SOF segment (marker M) at SEG of LEN into INFO -> 0 or the error"
  (declare (type u64 m seg len scale info))
  (let ((nc (if (< len 8) 0 (mem-read 8 (+ seg 5)))) (h (mem-read 16 (+ seg 1) :be)) (w (mem-read 16 (+ seg 3) :be))
        (hmax 1) (vmax 1) (r 0))
    (declare (type u64 hmax vmax r))
    (cond ((or (= nc 0) (< len (+ 8 (* 3 nc))) (= w 0)) +jpd-error-data+)
          (t (dotimes (i 9) (mem-write 32 (+ info (* 4 i)) 0 :le))
             (mem-write 32 info w :le)
             (mem-write 32 (+ info 4) h :le)
             (if (or (> m #xC2) (/= (mem-read 8 seg) 8) (> nc 4) (= h 0))
                 +jpd-error-unsupported+
                 (progn
                   (dotimes (i nc)
                     (let ((f (mem-read 8 (+ seg 7 (* 3 i)))))
                       (if (or (< (ash f -4) 1) (> (ash f -4) 4) (< (logand f 15) 1) (> (logand f 15) 4))
                           (setq r +jpd-error-data+)
                           (progn (mem-write 8 (+ info 12 i) (mem-read 8 (+ seg 6 (* 3 i))))
                                  (mem-write 8 (+ info 16 i) f)
                                  (setq hmax (max hmax (ash f -4)) vmax (max vmax (logand f 15)))))))
                   (if (/= r 0)
                       r
                       (let ((f1 (mem-read 8 (+ info 17))) (f2 (mem-read 8 (+ info 18))))
                         (mem-write 16 (+ info 10) nc :le)
                         (when (= m #xC2)        ; a progressive frame keeps every coefficient (16 bits) of its MCUs
                           (let ((mx (ceiling w (* hmax 8))) (my (ceiling h (* vmax 8))) (c 0))
                             (declare (type u64 c))
                             (dotimes (i nc)
                               (let ((f (mem-read 8 (+ info 16 i))))
                                 (setq c (+ c (* mx (ash f -4) my (logand f 15) 128)))))
                             (mem-write 32 (+ info 20) c :le)))
                         (mem-write 16 (+ info 8) (case nc (1 2) (3 1) (otherwise 0)) :le)
                         (mem-write 32 (+ info 24)
                                    (if (or (= nc 1) (and (= f1 #x11) (= f2 #x11) (<= hmax 2) (<= vmax 2))) 1 2) :le)
                         (mem-write 32 (+ info 28) (ceiling w scale) :le)
                         (mem-write 32 (+ info 32) (ceiling h scale) :le)
                         0))))))))

(defhle "libSceJpegDec" "sceJpegDecQueryMemorySize" :ret :i32 :args ((p :addr))
  (let ((r (jpd-create-check p))) (if (/= r 0) r 16)))

(defhle "libSceJpegDec" "sceJpegDecCreate" :ret :i32 :args ((p :addr) (mem :addr) (size :u32) (out :addr))
  (let ((r (jpd-create-check p)))
    (cond ((/= r 0) r)
          ((or (= mem 0) (= out 0)) +jpd-error-addr+)
          ((< (wrap 32 size) 16) +jpd-error-size+)
          (t (mem-write 32 mem +jpd-magic+ :le)
             (mem-write 32 (+ mem 4) 0 :le)
             (mem-write 32 (+ mem 8) (mem-read 32 (+ p 4) :le) :le)
             (mem-write 32 (+ mem 12) (mem-read 32 (+ p 8) :le) :le)
             (mem-write 64 out mem :le)
             0))))

(defun jpd-handle-p (h) (declare (type u64 h)) (and (/= h 0) (= (mem-read 32 h :le) +jpd-magic+)))

(defhle "libSceJpegDec" "sceJpegDecDelete" :ret :i32 :args ((h :addr))
  (if (jpd-handle-p h) (progn (mem-write 32 h 0 :le) 0) +jpd-error-handle+))

(defhle "libSceJpegDec" "sceJpegDecParseHeader" :ret :i32 :args ((p :addr) (info :addr))
  (cond ((or (= p 0) (= info 0) (= (mem-read 64 p :le) 0)) +jpd-error-addr+)
        ((= (mem-read 32 (+ p 8) :le) 0) +jpd-error-size+)
        ((not (jpd-scale-ok (mem-read 16 (+ p 12) :le) (mem-read 16 (+ p 14) :le))) +jpd-error-param+)
        (t (jpd-parse (mem-read 64 p :le) (mem-read 32 (+ p 8) :le) (mem-read 16 (+ p 14) :le) info))))

(defun jpd-mean (tmp iw ih x y s)
  "the mean colour (R | G << 8 | B << 16) of the S x S block of output pixel X, Y of the IW x IH RGBA picture at TMP"
  (declare (type u64 tmp iw ih x y s))
  (let ((x1 (min (* (+ x 1) s) iw)) (y1 (min (* (+ y 1) s) ih)) (r 0) (g 0) (b 0))
    (declare (type u64 r g b))
    (loop for sy from (* y s) below y1
          do (loop for sx from (* x s) below x1
                   do (let ((p (+ tmp (* 4 (+ (* sy iw) sx)))))
                        (setq r (+ r (mem-read 8 p)) g (+ g (mem-read 8 (+ p 1))) b (+ b (mem-read 8 (+ p 2)))))))
    (let ((c (* (- x1 (* x s)) (- y1 (* y s)))))
      (logior (floor (+ r (floor c 2)) c) (ash (floor (+ g (floor c 2)) c) 8) (ash (floor (+ b (floor c 2)) c) 16)))))
(defun jpd-luma (c)
  (declare (type u64 c))
  (ash (+ (* 77 (ldb (byte 8 0) c)) (* 150 (ldb (byte 8 8) c)) (* 29 (ldb (byte 8 16) c)) 128) -8))
;; JFIF's Cb (CR 0) or Cr (CR 1) of two pixels' mean, half rounded down: never below 0 (65791 > 128 * 510)
(defun jpd-chroma (p q cr)
  (declare (type u64 p q cr))
  (let ((r (+ (ldb (byte 8 0) p) (ldb (byte 8 0) q))) (g (+ (ldb (byte 8 8) p) (ldb (byte 8 8) q)))
        (b (+ (ldb (byte 8 16) p) (ldb (byte 8 16) q))))
    (if (= cr 0)
        (ash (- (+ 65791 (* 128 b)) (* 43 r) (* 85 g)) -9)
        (ash (- (+ 65791 (* 128 r)) (* 107 g) (* 21 b)) -9))))

(defun jpd-decode (src n iw ih tmp)
  "the JPEG at SRC (N bytes) as IW x IH RGBA at TMP by the media host -> 0, or 1 when it cannot"
  (declare (type u64 src n iw ih tmp))
  (let ((h (host-media-open media-jpeg)))
    (cond ((= h host-media-unbuilt)
           (say 1 "jpegdec: this build has no media host (XSPE_MEDIA_HOST none): no JPEG is decoded")
           1)
          ((< h 0) (say 1 "jpegdec: the media host has no JPEG decoder") 1)
          (t (let* ((in (host-media-input h (wrap 32 src) (wrap 32 n))) (d (if (< in 0) in (host-media-decode h (wrap 32 n)))))
               (let ((r (if (or (<= d 0) (/= (host-media-width h) iw) (/= (host-media-height h) ih)
                                (< (host-media-image h (wrap 32 tmp) (wrap 32 (* 4 iw)) media-pixel-rgba) 0))
                            1 0)))
                 (host-media-close h)
                 r))))))

(defun jpd-decode-entry (h p out)
  (declare (type u64 h p out))
  (let ((fmt (if (= p 0) 0 (mem-read 16 (+ p #x28) :le))))
    (cond ((not (jpd-handle-p h)) +jpd-error-handle+)
          ((or (= p 0) (= (mem-read 64 p :le) 0) (= (mem-read 64 (+ p 8) :le) 0)
               (and (/= fmt 11) (/= (logand (mem-read 64 (+ p 8) :le) 3) 0)))
           +jpd-error-addr+)
          ((or (= (mem-read 32 (+ p #x18) :le) 0) (= (mem-read 32 (+ p #x1C) :le) 0)) +jpd-error-size+)
          ((or (not (jpd-scale-ok (mem-read 16 (+ p #x24) :le) (mem-read 16 (+ p #x26) :le)))
               (> (mem-read 16 (+ p #x2A) :le) 255) (not (or (= fmt 0) (= fmt 1) (= fmt 10) (= fmt 11)))
               (and (/= fmt 11) (/= (logand (mem-read 32 (+ p #x2C) :le) 3) 0)))
           +jpd-error-param+)
          (t (let* ((info (kmem-alloc 64 16)) (scale (mem-read 16 (+ p #x26) :le))
                    (r (jpd-parse (mem-read 64 p :le) (mem-read 32 (+ p #x18) :le) scale info)))
               (prog1 (if (/= r 0) r (jpd-decode-to h p out info scale fmt))
                 (kmem-free info 64 0)))))))

(defhle "libSceJpegDec" "sceJpegDecDecode" :ret :i32 :args ((h :addr) (p :addr) (out :addr))
  (jpd-decode-entry h p out))
(defhle "libSceJpegDec" "sceJpegDecDecodeWithInputControl" :ret :i32 :args ((handle :addr) (param :addr) (image-info :addr))
  (jpd-decode-entry handle param image-info))

(defun jpd-decode-to (h p out info scale fmt)
  (declare (type u64 h p out info scale fmt))
  (let* ((w (mem-read 32 (+ info #x1C) :le)) (ht (mem-read 32 (+ info #x20) :le))
         (iw (mem-read 32 info :le)) (ih (mem-read 32 (+ info 4) :le))
         (row (case fmt (10 (* 4 (ceiling w 2))) (11 w) (otherwise (* 4 w))))
         (pitch (if (= (mem-read 32 (+ p #x2C) :le) 0) row (mem-read 32 (+ p #x2C) :le)))
         (large (or (> w 32767) (> ht 32767))))
    (cond ((= (mem-read 16 (+ info 8) :le) 0) +jpd-error-unsupported+)
          ((or (> w (mem-read 32 (+ h 12) :le)) (> (mem-read 32 (+ info #x18) :le) (mem-read 32 (+ h 8) :le)))
           +jpd-error-work+)
          ((or (> (mem-read 32 (+ info #x14) :le) (mem-read 32 (+ p #x20) :le))
               (and (/= (mem-read 32 (+ info #x14) :le) 0) (= (mem-read 64 (+ p #x10) :le) 0)))
           +jpd-error-coef+)
          ((and large (= out 0)) +jpd-error-addr+)
          ((< pitch row) +jpd-error-param+)
          ((> (* pitch ht) (mem-read 32 (+ p #x1C) :le)) +jpd-error-size+)
          (t (let ((tmp (kmem-alloc (* 4 iw ih) 64)) (dst (mem-read 64 (+ p 8) :le)) (alpha (mem-read 16 (+ p #x2A) :le)))
               (if (or (= tmp 0) (/= (jpd-decode (mem-read 64 p :le) (mem-read 32 (+ p #x18) :le) iw ih tmp) 0))
                   (progn (when (/= tmp 0) (kmem-free tmp (* 4 iw ih) 0)) +jpd-error-decode+)
                   (progn
                     (dotimes (y ht)
                       (let ((d (+ dst (* y pitch))))
                         (dotimes (x w)
                           (let ((c (jpd-mean tmp iw ih x y scale)))
                             (case fmt
                               (0 (mem-write 32 (+ d (* 4 x)) (logior c (ash alpha 24)) :le))
                               (1 (mem-write 32 (+ d (* 4 x)) (logior (ldb (byte 8 16) c) (ash (ldb (byte 8 8) c) 8)
                                                                      (ash (ldb (byte 8 0) c) 16) (ash alpha 24))
                                             :le))
                               (11 (mem-write 8 (+ d x) (jpd-luma c)))
                               (otherwise          ; a pair a word; an odd width repeats its last pixel
                                (when (= (logand x 1) 0)
                                  (let ((q (if (< (+ x 1) w) (jpd-mean tmp iw ih (+ x 1) y scale) c))
                                        (a (+ d (* 2 x))))
                                    (mem-write 8 a (jpd-luma c)) (mem-write 8 (+ a 1) (jpd-chroma c q 0))
                                    (mem-write 8 (+ a 2) (jpd-luma q)) (mem-write 8 (+ a 3) (jpd-chroma c q 1))))))))))
                     (kmem-free tmp (* 4 iw ih) 0)
                     (when (/= out 0) (dotimes (i 9) (mem-write 32 (+ out (* 4 i)) (mem-read 32 (+ info (* 4 i)) :le) :le)))
                     (if large 0 (logior (ash w 16) ht)))))))))

;;; ---- JpegEnc ------------------------------------------------------------------------------------------
;;; CreateParam {u32 this size (8), attribute (0)}; EncodeParam (48) {image * 0, jpeg * 8, u32 image
;;; size #x10, jpeg size #x14, width #x18, height #x1C, pitch #x20, u16 pixel format #x24, encode
;;; mode #x26, colour space #x28 (1 YCC, 2 grey), u8 sampling #x2A (0 full, 1 4:2:2, 2 4:2:0),
;;; compression ratio #x2B, s32 restart interval #x2C}; OutputInfo {u32 data size, processed height}

(defconstant +jpe-error-addr+ #x80650101)
(defconstant +jpe-error-size+ #x80650102)
(defconstant +jpe-error-param+ #x80650103)
(defconstant +jpe-error-handle+ #x80650104)
(defconstant +jpe-error-overflow+ #x80650110)
(defconstant +jpe-magic+ #x4547504A)                   ; "JPGE"

(defun jpe-create-check (p)
  (declare (type u64 p))
  (cond ((= p 0) +jpe-error-addr+)
        ((/= (mem-read 32 p :le) 8) +jpe-error-size+)
        ((/= (mem-read 32 (+ p 4) :le) 0) +jpe-error-param+)
        (t 0)))

(defhle "libSceJpegEnc" "sceJpegEncQueryMemorySize" :ret :i32 :args ((p :addr))
  (let ((r (jpe-create-check p))) (if (/= r 0) r 8)))

(defhle "libSceJpegEnc" "sceJpegEncCreate" :ret :i32 :args ((p :addr) (mem :addr) (size :u32) (out :addr))
  (let ((r (jpe-create-check p)))
    (cond ((/= r 0) r)
          ((or (= mem 0) (= out 0)) +jpe-error-addr+)
          ((< (wrap 32 size) 8) +jpe-error-size+)
          (t (mem-write 64 mem +jpe-magic+ :le) (mem-write 64 out mem :le) 0))))

(defun jpe-handle-p (h) (declare (type u64 h)) (and (/= h 0) (= (mem-read 32 h :le) +jpe-magic+)))

(defhle "libSceJpegEnc" "sceJpegEncDelete" :ret :i32 :args ((h :addr))
  (if (jpe-handle-p h) (progn (mem-write 32 h 0 :le) 0) +jpe-error-handle+))

(defhle "libSceJpegEnc" "sceJpegEncEncode" :ret :i32 :args ((h :addr) (p :addr) (out :addr))
  (let ((fmt (if (= p 0) 0 (mem-read 16 (+ p #x24) :le))))
    (cond ((not (jpe-handle-p h)) +jpe-error-handle+)
          ((or (= p 0) (= (mem-read 64 p :le) 0) (= (mem-read 64 (+ p 8) :le) 0)
               (and (/= fmt 11) (/= (logand (mem-read 64 p :le) 3) 0)))
           +jpe-error-addr+)
          (t (let* ((w (mem-read 32 (+ p #x18) :le)) (ht (mem-read 32 (+ p #x1C) :le)) (pitch (mem-read 32 (+ p #x20) :le))
                    (cs (mem-read 16 (+ p #x28) :le)) (smp (mem-read 8 (+ p #x2A))) (ri (mem-read 32 (+ p #x2C) :le))
                    (row (case fmt (10 (* 4 (ceiling w 2))) (11 w) (otherwise (* 4 w))))
                    (ycc (and (= cs 1) (/= fmt 11) (or (= smp 1) (= smp 2)))))
               (cond ((or (= w 0) (> w #xFFFF) (= ht 0) (> ht #xFFFF) (< pitch row)
                          (and (/= fmt 11) (/= (logand pitch 3) 0)) (not (or (= fmt 0) (= fmt 1) (= fmt 10) (= fmt 11)))
                          (> (mem-read 16 (+ p #x26) :le) 1) (not (or ycc (and (= cs 2) (= smp 0))))
                          (and (> ri #xFFFF) (/= ri #xFFFFFFFF)))
                      +jpe-error-param+)
                     ((or (= (mem-read 32 (+ p #x14) :le) 0) (> (* pitch ht) (mem-read 32 (+ p #x10) :le))) +jpe-error-size+)
                     (t (say 1 "jpegenc: no JPEG encoder in the kit (no codec written by hand): an encode gives nothing")
                        (when (/= out 0) (mem-write 64 out 0 :le))
                        +jpe-error-overflow+)))))))

;;; ---- PngDec -------------------------------------------------------------------------------------------
;;; CreateParam {u32 this size, attribute (0, or 1: 16-bit depth), max image width}
;;; ParseParam {png *, u32 size #x8, reserved #xC (0)}
;;; DecodeParam {png * 0, image * 8, u32 png size #x10, image size #x14, u16 pixel format #x18 (0 RGBA,
;;;   1 BGRA), alpha #x1A, u32 pitch #x1C}
;;; ImageInfo (16) {u32 width, height, u16 colour space #x8 (2 grey, 3 RGB, 4 CLUT, 18 grey and alpha,
;;;   19 RGBA), bit depth #xA, u32 flags #xC (1 Adam7, 2 a tRNS chunk)}

(defconstant +pngd-error-addr+ #x80690001)
(defconstant +pngd-error-size+ #x80690002)
(defconstant +pngd-error-param+ #x80690003)
(defconstant +pngd-error-handle+ #x80690004)
(defconstant +pngd-error-work+ #x80690005)
(defconstant +pngd-error-data+ #x80690010)
(defconstant +pngd-error-decode+ #x80690012)
(defconstant +pngd-magic+ #x44474E50)                  ; "PNGD"

(defun pngd-create-check (p)
  (declare (type u64 p))
  (cond ((= p 0) +pngd-error-param+)
        ((> (mem-read 32 (+ p 4) :le) 1) +pngd-error-param+)
        ((= (mem-read 32 (+ p 8) :le) 0) +pngd-error-size+)
        (t 0)))

(defhle "libScePngDec" "scePngDecQueryMemorySize" :ret :i32 :args ((p :addr))
  (let ((r (pngd-create-check p))) (if (/= r 0) r 8)))

(defhle "libScePngDec" "scePngDecCreate" :ret :i32 :args ((p :addr) (mem :addr) (size :u32) (out :addr))
  (cond ((or (= p 0) (= out 0)) +pngd-error-param+)
        ((/= (pngd-create-check p) 0) (pngd-create-check p))
        ((= mem 0) +pngd-error-addr+)
        ((< (wrap 32 size) 8) +pngd-error-work+)
        (t (mem-write 64 mem +pngd-magic+ :le) (mem-write 64 out mem :le) 0)))

(defun pngd-handle-p (h) (declare (type u64 h)) (and (/= h 0) (= (mem-read 32 h :le) +pngd-magic+)))

(defhle "libScePngDec" "scePngDecDelete" :ret :i32 :args ((h :addr))
  (if (pngd-handle-p h) (progn (mem-write 32 h 0 :le) 0) +pngd-error-handle+))

(defun pngd-info (out)
  "what PNG-PARSE read into the ImageInfo at OUT (when not null)"
  (declare (type u64 out))
  (when (/= out 0)
    (mem-write 32 out *png-width* :le)
    (mem-write 32 (+ out 4) *png-height* :le)
    (mem-write 16 (+ out 8) (case *png-ctype* (0 2) (2 3) (3 4) (4 18) (otherwise 19)) :le)
    (mem-write 16 (+ out 10) *png-depth* :le)
    (mem-write 32 (+ out 12) (logior (if (= *png-interlace* 1) 1 0) (if (/= lib::*png-trns* 0) 2 0)) :le))
  nil)

(defhle "libScePngDec" "scePngDecParseHeader" :ret :i32 :args ((p :addr) (out :addr))
  (cond ((or (= p 0) (= out 0)) +pngd-error-param+)
        ((= (mem-read 64 p :le) 0) +pngd-error-addr+)
        ((/= (mem-read 32 (+ p 12) :le) 0) +pngd-error-param+)
        ((/= (png-parse (wrap 32 (mem-read 64 p :le)) (mem-read 32 (+ p 8) :le) 1) fmt-ok) +pngd-error-data+)
        (t (pngd-info out) 0)))

(defun pngd-decode-entry (h p out)
  (declare (type u64 h p out))
  (cond ((not (pngd-handle-p h)) +pngd-error-handle+)
        ((= p 0) +pngd-error-param+)
        ((or (= (mem-read 64 p :le) 0) (= (mem-read 64 (+ p 8) :le) 0)) +pngd-error-addr+)
        ((> (mem-read 16 (+ p #x18) :le) 1) +pngd-error-param+)
        ((/= (png-parse (wrap 32 (mem-read 64 p :le)) (mem-read 32 (+ p #x10) :le) 0) fmt-ok) +pngd-error-data+)
        (t (pngd-info out)
           (let* ((w *png-width*) (ht *png-height*) (src (mem-read 64 p :le)) (n (mem-read 32 (+ p #x10) :le))
                  (dst (mem-read 64 (+ p 8) :le))
                  (pitch (if (= (mem-read 32 (+ p #x1C) :le) 0) (* 4 w) (mem-read 32 (+ p #x1C) :le)))
                  (fixed (if (or (= *png-ctype* 4) (= *png-ctype* 6) (/= lib::*png-trns* 0)) 0 1))
                  (need (png-raw-size)) (isize *png-idat-size*))
             (if (or (< pitch (* 4 w)) (> (+ (* pitch (- ht 1)) (* 4 w)) (mem-read 32 (+ p #x14) :le)))
                 +pngd-error-size+
                 (let* ((idat (kmem-alloc (max isize 16) 16)) (raw (if (= idat 0) 0 (kmem-alloc (max need 16) 16)))
                        (r (if (= raw 0)
                               fmt-e-space
                               (png-decode (wrap 32 src) n (wrap 32 idat) (wrap 32 raw) (wrap 32 dst) (wrap 32 pitch) 0
                                           fixed (min (mem-read 16 (+ p #x1A) :le) 255) 0))))
                   (when (/= raw 0) (kmem-free raw (max need 16) 0))
                   (when (/= idat 0) (kmem-free idat (max isize 16) 0))
                   (cond ((/= r fmt-ok) +pngd-error-decode+)
                         (t (when (= (mem-read 16 (+ p #x18) :le) 1)            ; BGRA: R and B swapped
                              (dotimes (y ht)
                                (dotimes (x w)
                                  (let* ((a (+ dst (* y pitch) (* 4 x))) (c (mem-read 8 a)))
                                    (mem-write 8 a (mem-read 8 (+ a 2))) (mem-write 8 (+ a 2) c)))))
                            (if (or (> w 32767) (> ht 32767)) 0 (logior (ash w 16) ht))))))))))

(defhle "libScePngDec" "scePngDecDecode" :ret :i32 :args ((h :addr) (p :addr) (out :addr))
  (pngd-decode-entry h p out))
(defhle "libScePngDec" "scePngDecDecodeWithInputControl" :ret :i32 :args ((handle :addr) (param :addr) (image-info :addr))
  (pngd-decode-entry handle param image-info))

;;; ---- PngEnc -------------------------------------------------------------------------------------------
;;; CreateParam (16) {u32 this size, attribute (0), max image width (1..1000000), max filters (0..4)}
;;; EncodeParam (48) {image * 0, png * 8, u32 image size #x10, png size #x14, width #x18, height #x1C,
;;;   pitch #x20, u16 pixel format #x24 (0 RGBA, 1 BGRA), colour space #x26 (3 RGB, 19 RGBA), bit
;;;   depth #x28 (8), CLUT entries #x2A (0), filters #x2C (bits: 1 sub, 2 up, 4 average, 8 Paeth),
;;;   compression level #x2E (0..9)}; OutputInfo {u32 data size, processed height}

(defconstant +pnge-error-addr+ #x80690101)
(defconstant +pnge-error-size+ #x80690102)
(defconstant +pnge-error-param+ #x80690103)
(defconstant +pnge-error-handle+ #x80690104)
(defconstant +pnge-error-overflow+ #x80690110)
(defconstant +pnge-error-fatal+ #x80690120)
(defconstant +pnge-magic+ #x45474E50)                  ; "PNGE"

(defun pnge-create-check (p)
  (declare (type u64 p))
  (cond ((= p 0) +pnge-error-addr+)
        ((or (/= (mem-read 32 p :le) 16) (/= (mem-read 32 (+ p 4) :le) 0) (> (mem-read 32 (+ p 12) :le) 4)) +pnge-error-param+)
        ((or (= (mem-read 32 (+ p 8) :le) 0) (> (mem-read 32 (+ p 8) :le) 1000000)) +pnge-error-size+)
        (t 0)))

(defhle "libScePngEnc" "scePngEncQueryMemorySize" :ret :i32 :args ((p :addr))
  (let ((r (pnge-create-check p))) (if (/= r 0) r 16)))

(defhle "libScePngEnc" "scePngEncCreate" :ret :i32 :args ((p :addr) (mem :addr) (size :u32) (out :addr))
  (let ((r (pnge-create-check p)))
    (cond ((/= r 0) r)
          ((or (= mem 0) (= out 0)) +pnge-error-addr+)
          ((< (wrap 32 size) 16) +pnge-error-size+)
          (t (mem-write 64 mem +pnge-magic+ :le)
             (mem-write 32 (+ mem 8) (mem-read 32 (+ p 8) :le) :le)
             (mem-write 32 (+ mem 12) (mem-read 32 (+ p 12) :le) :le)
             (mem-write 64 out mem :le)
             0))))

(defun pnge-handle-p (h) (declare (type u64 h)) (and (/= h 0) (= (mem-read 32 h :le) +pnge-magic+)))

(defhle "libScePngEnc" "scePngEncDelete" :ret :i32 :args ((h :addr))
  (if (pnge-handle-p h) (progn (mem-write 32 h 0 :le) 0) +pnge-error-handle+))

(defun pnge-chunk (at type n)
  "the chunk of TYPE whose N data bytes are at AT + 8 framed: its length before, its CRC after -> its bytes"
  (declare (type u64 at type n))
  (mem-write 32 at n :be)
  (mem-write 32 (+ at 4) type :be)
  (mem-write 32 (+ at 8 n) (crc32 (wrap 32 (+ at 4)) (wrap 32 (+ n 4))) :be)
  (+ n 12))

(defun pnge-dist (x y) (declare (type u64 x y)) (if (> x y) (- x y) (- y x)))
;; each row's filter (PNG 9.2: 0 none, 1 sub, 2 up, 3 average, 4 Paeth): the one asked when only one
;; is, else none
(defun pnge-filter-rows (raw rb ht f bpp)
  "the rows at RAW (each a filter byte and RB bytes) filtered by F in place, the last first"
  (declare (type u64 raw rb ht f bpp))
  (loop for y from (- ht 1) downto 0
        do (let ((row (+ raw (* y (+ rb 1)) 1)))
             (mem-write 8 (- row 1) f)
             (when (/= f 0)
               (loop for i from (- rb 1) downto 0
                     do (let* ((a (if (>= i bpp) (mem-read 8 (+ row (- i bpp))) 0))
                               (b (if (> y 0) (mem-read 8 (+ (- row (+ rb 1)) i)) 0))
                               (c (if (and (> y 0) (>= i bpp)) (mem-read 8 (- (+ row i) (+ rb 1) bpp)) 0))
                               (x (mem-read 8 (+ row i))))
                          (mem-write 8 (+ row i)
                                     (logand #xFF (- (+ x 256)
                                                     (case f (1 a) (2 b) (3 (floor (+ a b) 2))
                                                       (otherwise
                                                        ;; Paeth: p = a + b - c, so |p - a| = |b - c| and so on
                                                        (let ((pa (pnge-dist b c)) (pb (pnge-dist a c)) (pc (pnge-dist (+ a b) (* 2 c))))
                                                          (cond ((and (<= pa pb) (<= pa pc)) a) ((<= pb pc) b) (t c)))))))))))))
  nil)

(defhle "libScePngEnc" "scePngEncEncode" :ret :i32 :args ((h :addr) (p :addr) (out :addr))
  (cond ((not (pnge-handle-p h)) +pnge-error-handle+)
        ((= p 0) +pnge-error-param+)
        ((or (= (mem-read 64 p :le) 0) (= (mem-read 64 (+ p 8) :le) 0) (/= (logand (mem-read 64 p :le) 3) 0)) +pnge-error-addr+)
        ((or (> (mem-read 16 (+ p #x24) :le) 1)
             (let ((cs (mem-read 16 (+ p #x26) :le))) (and (/= cs 3) (/= cs 19)))
             (/= (mem-read 16 (+ p #x28) :le) 8) (/= (mem-read 16 (+ p #x2A) :le) 0) (> (mem-read 16 (+ p #x2E) :le) 9)
             (/= (logand (mem-read 16 (+ p #x2C) :le) (lognot 15)) 0)
             (> (logcount (mem-read 16 (+ p #x2C) :le)) (mem-read 32 (+ h 12) :le)))
         +pnge-error-param+)
        (t
         (let* ((w (mem-read 32 (+ p #x18) :le)) (ht (mem-read 32 (+ p #x1C) :le)) (pitch (mem-read 32 (+ p #x20) :le))
                (nc (if (= (mem-read 16 (+ p #x26) :le) 19) 4 3)) (rb (* w nc)) (room (mem-read 32 (+ p #x14) :le)))
           (cond ((or (= w 0) (= ht 0) (> w (mem-read 32 (+ h 8) :le)) (> w 1000000) (> ht 1000000)) +pnge-error-size+)
                 ((or (> (* (+ rb 1) ht) #x3FFFFFFF) (= room 0) (< pitch (* 4 w)) (/= (logand pitch 3) 0)
                      (> (* pitch ht) (mem-read 32 (+ p #x10) :le)))
                  +pnge-error-size+)
                 (t
                  (let ((raw (kmem-alloc (* (+ rb 1) ht) 16)) (src (mem-read 64 p :le)) (png (mem-read 64 (+ p 8) :le))
                        (bgr (= (mem-read 16 (+ p #x24) :le) 1)) (ft (mem-read 16 (+ p #x2C) :le)))
                    (if (= raw 0)
                        +pnge-error-fatal+
                        (let ((size 0))
                          (declare (type u64 size))
                          (dotimes (y ht)
                            (dotimes (x w)
                              (let ((s (+ src (* y pitch) (* 4 x))) (d (+ raw (* y (+ rb 1)) 1 (* nc x))))
                                (mem-write 8 d (mem-read 8 (+ s (if bgr 2 0))))
                                (mem-write 8 (+ d 1) (mem-read 8 (+ s 1)))
                                (mem-write 8 (+ d 2) (mem-read 8 (+ s (if bgr 0 2))))
                                (when (= nc 4) (mem-write 8 (+ d 3) (mem-read 8 (+ s 3)))))))
                          (pnge-filter-rows raw rb ht (case ft (1 1) (2 2) (4 3) (8 4) (otherwise 0)) nc)
                          (when (>= room 57)
                            (mem-write 32 png #x474E5089 :le) (mem-write 32 (+ png 4) #x0A1A0A0D :le)
                            (mem-write 32 (+ png 16) w :be) (mem-write 32 (+ png 20) ht :be)
                            (mem-write 8 (+ png 24) 8) (mem-write 8 (+ png 25) (if (= nc 4) 6 2))
                            (mem-write 8 (+ png 26) 0) (mem-write 8 (+ png 27) 0) (mem-write 8 (+ png 28) 0)
                            (pnge-chunk (+ png 8) #x49484452 13)
                            (let ((z (zlib-deflate (wrap 32 raw) (wrap 32 (* (+ rb 1) ht)) (wrap 32 (+ png 41)) (wrap 32 (- room 57)))))
                              (when (/= z 0)
                                (pnge-chunk (+ png 33) #x49444154 z)
                                (pnge-chunk (+ png 45 z) #x49454E44 0)
                                (setq size (+ 57 z)))))
                          (kmem-free raw (* (+ rb 1) ht) 0)
                          (when (/= out 0)
                            (mem-write 32 out size :le)
                            (mem-write 32 (+ out 4) (if (= size 0) 0 ht) :le))
                          (if (= size 0) +pnge-error-overflow+ size))))))))))
