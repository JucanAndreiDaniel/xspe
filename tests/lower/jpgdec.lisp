;; cellJpgDec lowered to C with the media layer on FFmpeg (a build with XSPE_WITH_FFMPEG): the JPEGs of
;; jpgdata.lisp (tests/lower/jpg-ref.py: baseline 4:4:4, 4:2:2 and 4:2:0, progressive, greyscale) decoded from
;; memory into RGBA, ARGB, RGB and grey and bottom to top, each compared byte for byte with FFmpeg's own decode of
;; the same bytes through the media layer (the alpha cellJpgDec puts in, the rows it reverses), and its RGB within
;; a tolerance of Pillow's decode, which has an IDCT of its own.
(in-package :sys.ps3.lv2)

(defconstant jt-m #x00010000)          ; the parameters
(defconstant jt-src #x00100000)        ; the JPEG
(defconstant jt-out #x00200000)        ; cellJpgDec's picture
(defconstant jt-ref #x00300000)        ; FFmpeg's, through the media layer
(defconstant jt-tolerance 16)          ; Pillow's decode against FFmpeg's, a channel

(declaim (type ppu *jt-cpu*))
(defvar *jt-cpu* (make-ppu))

(defun jt-line (label v)
  (declare (type u64 v))
  (host-write-string label) (host-write-string " ") (host-write-udec v) (host-newline))

(defun jt-create ()
  (guest-fill (+ jt-m #x10) 28 0)
  (mem-write 32 (+ jt-m #x1C) #x7000)
  (mem-write 32 (+ jt-m #x24) #x7008)
  (call-hle "cellJpgDec" "cellJpgDecCreate" *jt-cpu* jt-m (+ jt-m #x10) (+ jt-m #x30)))

(defun jt-header (n)
  "open the N-byte JPEG at JT-SRC and read its header -> the result; the stream stays open"
  (declare (type u32 n))
  (let ((src (+ jt-m #x40)))
    (mem-write 32 src 1) (mem-write 32 (+ src 20) jt-src) (mem-write 32 (+ src 24) n)
    (let ((o (call-hle "cellJpgDec" "cellJpgDecOpen" *jt-cpu* (mem-read 32 jt-m) (+ jt-m 4) src (+ jt-m #x60))))
      (if (/= o cell_ok)
          o
          (call-hle "cellJpgDec" "cellJpgDecReadHeader" *jt-cpu* (mem-read 32 jt-m) (mem-read 32 (+ jt-m 4))
                    (+ jt-m #x70))))))

(defun jt-decode (n space alpha mode pitch)
  "the N-byte JPEG at JT-SRC decoded by cellJpgDec into JT-OUT -> the first call that failed, or 0"
  (declare (type u32 n space alpha mode pitch))
  (let ((h (jt-header n)) (in (+ jt-m #x90)))
    (when (/= h cell_ok) (return-from jt-decode h))
    (guest-fill in 24 0)
    (mem-write 32 (+ in 4) 1) (mem-write 32 (+ in 12) mode) (mem-write 32 (+ in 16) space) (mem-write 8 (+ in 20) alpha)
    (let ((s (call-hle "cellJpgDec" "cellJpgDecSetParameter" *jt-cpu* (mem-read 32 jt-m) (mem-read 32 (+ jt-m 4)) in
                       (+ jt-m #xB0))))
      (mem-write 64 (+ jt-m #xE0) pitch)
      (let ((d (if (/= s cell_ok)
                   s
                   (call-hle "cellJpgDec" "cellJpgDecDecodeData" *jt-cpu* (mem-read 32 jt-m) (mem-read 32 (+ jt-m 4))
                             jt-out (+ jt-m #xE0) (+ jt-m #xF0)))))
        (call-hle "cellJpgDec" "cellJpgDecClose" *jt-cpu* (mem-read 32 jt-m) (mem-read 32 (+ jt-m 4)))
        d))))

(defun jt-reference (n format pitch)
  "the N-byte JPEG at JT-SRC decoded by the media layer itself into JT-REF in FORMAT -> 0, or its error"
  (declare (type u32 n format pitch))
  (let ((h (lib:host-media-open lib:media-jpeg)))
    (if (< h 0)
        h
        (let* ((in (lib:host-media-input h jt-src n)) (r (if (< in 0) in (lib:host-media-decode h n)))
               (i (if (<= r 0) (if (= r 0) -100 r) (lib:host-media-image h jt-ref pitch format))))
          (lib:host-media-close h)
          i))))

(defun jt-diff (w h bytes pitch alpha at flip)
  "the bytes of the picture in JT-OUT that differ from JT-REF's, ALPHA at byte AT of each pixel (4 bytes),
   the rows reversed when FLIP is 1"
  (declare (type u32 w h bytes pitch alpha at) (type (unsigned-byte 1) flip))
  (let ((bad 0))
    (declare (type u32 bad))
    (dotimes (y h)
      (let ((o (+ jt-out (* pitch (if (= flip 1) (- h 1 y) y)))) (r (+ jt-ref (* pitch y))))
        (dotimes (i (* w bytes))
          (let ((want (if (and (= bytes 4) (= (mod i 4) at)) alpha (mem-read 8 (+ r i)))))
            (unless (= (mem-read 8 (+ o i)) want) (setq bad (+ bad 1)))))))
    bad))

(defun jt-one (n w h)
  "every output layout of the N-byte JPEG at JT-SRC against FFmpeg's own decode; JT-OUT left in RGB"
  (declare (type u32 n w h))
  (let ((p4 (+ (* 4 w) 8)) (p3 (+ (* 3 w) 5)) (p1 (+ w 3)))
    (jt-line "  RGBA, alpha 255, differing bytes"
             (if (and (= (jt-decode n 10 255 0 p4) 0) (= (jt-reference n lib:media-pixel-rgba p4) 0))
                 (jt-diff w h 4 p4 255 3 0) 999999))
    (jt-line "  ARGB, alpha 90, differing bytes"
             (if (and (= (jt-decode n 20 90 0 p4) 0) (= (jt-reference n lib:media-pixel-argb p4) 0))
                 (jt-diff w h 4 p4 90 0 0) 999999))
    (jt-line "  RGBA bottom to top, alpha 7, differing bytes"
             (if (and (= (jt-decode n 10 7 1 p4) 0) (= (jt-reference n lib:media-pixel-rgba p4) 0))
                 (jt-diff w h 4 p4 7 3 1) 999999))
    (jt-line "  grey, differing bytes"
             (if (and (= (jt-decode n 1 0 0 p1) 0) (= (jt-reference n lib:media-pixel-grey p1) 0))
                 (jt-diff w h 1 p1 0 9 0) 999999))
    (jt-line "  RGB, differing bytes"
             (if (and (= (jt-decode n 2 0 0 p3) 0) (= (jt-reference n lib:media-pixel-rgb p3) 0))
                 (jt-diff w h 3 p3 0 9 0) 999999))
    p3))

;; NAME's JPEG through cellJpgDec: its header, every layout against FFmpeg's, its RGB against Pillow's
(defmacro jt-jpeg (name data rgb w h comps)
  `(progn
     (lib:put-table jt-src ,data 0 (length ,data))
     (host-write-string ,name) (host-newline)
     (jt-line "  header" (jt-header (length ,data)))
     (call-hle "cellJpgDec" "cellJpgDecClose" *jt-cpu* (mem-read 32 jt-m) (mem-read 32 (+ jt-m 4)))
     (jt-line "  width" (mem-read 32 (+ jt-m #x70)))
     (jt-line "  height" (mem-read 32 (+ jt-m #x74)))
     (jt-line "  components" (mem-read 32 (+ jt-m #x78)))
     (jt-line "  colour space" (mem-read 32 (+ jt-m #x7C)))
     (unless (and (= (mem-read 32 (+ jt-m #x70)) ,w) (= (mem-read 32 (+ jt-m #x74)) ,h)
                  (= (mem-read 32 (+ jt-m #x78)) ,comps))
       (host-write-string "  FAIL: not the size and components it was made with") (host-newline))
     (let ((p3 (jt-one (length ,data) ,w ,h)) (worst 0))
       (declare (type u32 worst))
       (dotimes (y ,h)
         (dotimes (i (* 3 ,w))
           (let ((a (mem-read 8 (+ jt-out (* p3 y) i))) (b (aref ,rgb (+ (* 3 ,w y) i))))
             (setq worst (max worst (if (> a b) (- a b) (- b a)))))))
       (if (<= worst jt-tolerance)
           (host-write-string "  RGB within 16 of Pillow's: yes")
           (host-write-string "  RGB within 16 of Pillow's: NO"))
       (host-newline))))

(define-entry main "main" ()
  (jt-line "create" (jt-create))
  (each-jpeg jt-jpeg)
  (jt-line "destroy" (call-hle "cellJpgDec" "cellJpgDecDestroy" *jt-cpu* (mem-read 32 jt-m))))

#-ctil (main)
