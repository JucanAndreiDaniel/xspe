;;;; screen.lisp - Varvara's Screen device: two layers of 2-bit pixels, the pixel and sprite operations, the palette.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [VARVARA] "Screen", in [UXN11]'s terms where the page is silent:
;;;;
;;;;   #x20 vector     run 60 times a second (loop.lisp)
;;;;   #x22 width, #x24 height: a DEO2 resizes (each & #xfff) and clears the
;;;;                   layers; a DEI reads the size. 512 x 320 at boot
;;;;                   ([UXN11]'s 64 x 40 tiles of 8 pixels)
;;;;   #x26 auto       bit 0 x, bit 1 y, bit 2 the address, bits 4-7 the
;;;;                   number of extra sprites a sprite DEO draws
;;;;   #x28 x, #x2a y  signed shorts; #x2c addr: a sprite's address
;;;;   #x2e pixel      bit 7 fill, bit 6 the foreground layer, bit 5 flip y,
;;;;                   bit 4 flip x, bits 0-1 the colour
;;;;   #x2f sprite     bit 7 2 bits a pixel, bit 6 the foreground layer, bit
;;;;                   5 flip y, bit 4 flip x, bits 0-3 the blend
;;;;
;;;; The layers are a byte a pixel (state.lisp +LAYERS+), (width + 16) wide
;;;; and (height + 16) high, the picture at (8, 8): a sprite drawn across an
;;;; edge writes the margin. A pixel's byte has the background's colour in
;;;; bits 0-1 and the foreground's in bits 2-3; the picture shows the
;;;; foreground's colour where it is not 0 ("the foreground layer treats
;;;; color0 as transparent"), else the background's.
;;;;
;;;; A sprite's pixel of value c (0-3) becomes colour BLEND-LUT[blend][c]; a
;;;; blend divisible by 5 (0, 5, 10, 15) leaves the pixels of value 0 as
;;;; they were ("colors divisible by 5, are see-through"). The table and the
;;;; order of the auto moves are [UXN11]'s (blend_lut, screen_deo_sprite):
;;;; with auto x the extra sprites go down, with auto y to the right, and
;;;; after the DEO x moves by 8 with auto x and y with auto y (backwards when
;;;; flipped).

(in-package :sys.varvara)

(declaim (type u16 *screen-w* *screen-h*)
         (type (signed-byte 32) *rx* *ry*)
         (type u16 *ra*) (type u8 *rmx* *rmy* *rma* *rml* *rdx* *rdy*)
         (type (simple-array u32 (16)) *palette*)
         (type u64 *hash-every*))
(defparameter *screen-w* 0)
(defparameter *screen-h* 0)
(defparameter *rx* 0)
(defparameter *ry* 0)
(defparameter *ra* 0)
(defparameter *rmx* 0)
(defparameter *rmy* 0)
(defparameter *rma* 0)
(defparameter *rml* 0)
(defparameter *rdx* 0)
(defparameter *rdy* 0)
(defparameter *palette* (make-array 16 :element-type 'u32 :initial-element #x000000FF)
  "a layer byte's colour, #xRRGGBBAA")
(defparameter *hash-every* 0)

;; [UXN11] blend_lut: for each blend, the background's colours of pixel values 0-3 (the foreground's are
;; these times 4)
(defparameter *blend-lut*
  (make-array 64 :element-type 'u8
                 :initial-contents '(0 0 1 2  0 1 2 3  0 2 3 1  0 3 1 2  1 0 1 2  1 1 2 3  1 2 3 1  1 3 1 2
                                     2 0 1 2  2 1 2 3  2 2 3 1  2 3 1 2  3 0 1 2  3 1 2 3  3 2 3 1  3 3 1 2)))
(declaim (type (simple-array u8 (64)) *blend-lut*))

(defun vv-size () (+ *screen-w* (ash *screen-h* 16)))

(defmacro layer-at (i) `(mem-read 8 (+ +layers+ ,i)))
(defmacro set-layer-at (i v) `(mem-write 8 (+ +layers+ ,i) ,v))

(defun screen-resize (w h)
  "the screen at W x H, its layers cleared; the size on the device page"
  (declare (type u32 w h))
  (when (or (/= w *screen-w*) (/= h *screen-h*))
    (setq *screen-w* w *screen-h* h)
    (uxn-set-dev16 #x22 w)
    (uxn-set-dev16 #x24 h)
    (dotimes (i (* (+ w 16) (+ h 16))) (set-layer-at i 0)))
  nil)

(defparameter *colors* (make-array 4 :element-type 'u32 :initial-element #x000000FF))
(declaim (type (simple-array u32 (4)) *colors*))

(defun screen-colorize ()
  "the 4 colours from System's red, green and blue shorts, a nibble each, colour 0 the top nibble"
  (dotimes (i 4)
    (let* ((shift (if (= (logand i 1) 0) 4 0)) (k (ash i -1))
           (r (logand (ash (uxn-dev8 (+ #x08 k)) (- shift)) 15))
           (g (logand (ash (uxn-dev8 (+ #x0a k)) (- shift)) 15))
           (b (logand (ash (uxn-dev8 (+ #x0c k)) (- shift)) 15)))
      (setf (aref *colors* i) (logior (ash (* r 17) 24) (ash (* g 17) 16) (ash (* b 17) 8) #xFF))))
  ;; [UXN11]: screen_palette[i] = colors[i < 4 ? i : i >> 2], i the layer byte
  (dotimes (i 16)
    (setf (aref *palette* i) (aref *colors* (if (< i 4) i (ash i -2)))))
  nil)

(defun vv-pixel (x y)
  "the picture's pixel at X, Y: #xRRGGBBAA"
  (declare (type u32 x y))
  (aref *palette* (logand (layer-at (+ (* (+ y 8) (+ *screen-w* 16)) x 8)) 15)))

(define-picture-hash vv-frame-hash (vv-size) (x y) (vv-pixel x y))

(declaim (notinline vv-show))
(defun vv-show ()
  "show the picture: nothing without a presenter (show.lisp defines it again)"
  nil)

(defun screen-pixel-deo ()
  (let* ((ctrl (uxn-dev8 #x2e)) (fg (logbitp 6 ctrl))
         (x (if (< *rx* 0) 0 *rx*)) (y (if (< *ry* 0) 0 *ry*))
         (mask (if fg 3 12)) (color (if fg (ash (logand ctrl 3) 2) (logand ctrl 3)))
         (stride (+ *screen-w* 16)))
    (declare (type (signed-byte 32) x y) (type u32 stride))
    (when (and (< x *screen-w*) (< y *screen-h*))
      (if (logbitp 7 ctrl)
          ;; fill from x, y to the edges (or from the edges to x, y when flipped)
          (let* ((x1 (if (logbitp 4 ctrl) 8 (+ x 8))) (x2 (if (logbitp 4 ctrl) x *screen-w*))
                 (y1 (if (logbitp 5 ctrl) 8 (+ y 8))) (y2 (if (logbitp 5 ctrl) y *screen-h*))
                 (hor (- (+ x2 8) x1)) (ver (- (+ y2 8) y1)))
            (declare (type (signed-byte 32) x1 x2 y1 y2 hor ver))
            (dotimes (j ver)
              (let ((row (+ (* (+ y1 j) stride) x1)))
                (dotimes (i hor)
                  (set-layer-at (+ row i) (logior (logand (layer-at (+ row i)) mask) color))))))
          (let ((at (+ (* (+ y 8) stride) x 8)))
            (set-layer-at at (logior (logand (layer-at at) mask) color))
            (when (/= *rmx* 0) (setq *rx* (+ *rx* (if (logbitp 4 ctrl) -1 1))))
            (when (/= *rmy* 0) (setq *ry* (+ *ry* (if (logbitp 5 ctrl) -1 1))))))))
  nil)

(defun screen-sprite-deo ()
  (let* ((ctrl (uxn-dev8 #x2f)) (flipx (logbitp 4 ctrl)) (flipy (logbitp 5 ctrl))
         (dx (if flipx (- *rdy*) *rdy*)) (dy (if flipy (- *rdx*) *rdx*))
         (row-start (if flipx 0 7)) (row-delta (if flipx 1 -1))
         (col-start (if flipy 7 0)) (col-delta (if flipy -1 1))
         (fg (logbitp 6 ctrl)) (layer-mask (if fg 3 12)) (twobpp (logbitp 7 ctrl))
         (addr-incr (if twobpp (* 2 *rma*) *rma*))
         (stride (+ *screen-w* 16)) (hmar2 (+ *screen-h* 16))
         (blend (logand ctrl 15)) (opaque (/= (mod blend 5) 0))
         (x *rx*) (y *ry*))
    (declare (type (signed-byte 32) dx dy row-start row-delta col-start col-delta x y)
             (type u32 stride hmar2 addr-incr))
    (dotimes (i (+ *rml* 1))
      (unless (or (< x -8) (< y -8) (> (+ x 16) stride) (> (+ y 16) hmar2))
        (dotimes (j 8)
          (let* ((src (+ *ra* col-start (* j col-delta)))
                 (ch1 (uxn-ram8 src)) (ch2 (if twobpp (ash (uxn-ram8 (+ src 8)) 1) 0))
                 (base (+ (* (+ y 8 j) stride) x 8)))
            (declare (type u32 ch1 ch2) (type (signed-byte 64) base))
            (dotimes (k 8)
              (let* ((row (+ row-start (* k row-delta)))
                     (c (logior (logand (ash ch1 (- row)) 1) (logand (ash ch2 (- row)) 2))))
                (when (or opaque (/= c 0))
                  (let ((v (aref *blend-lut* (+ (* blend 4) c))))
                    (set-layer-at (+ base k) (logior (logand (layer-at (+ base k)) layer-mask)
                                                     (if fg (ash v 2) v))))))))))
      (setq x (+ x dx) y (+ y dy) *ra* (wrap 16 (+ *ra* addr-incr))))
    (when (/= *rmx* 0) (setq *rx* (+ *rx* (if flipx (- *rdx*) *rdx*))))
    (when (/= *rmy* 0) (setq *ry* (+ *ry* (if flipy (- *rdy*) *rdy*)))))
  nil)

;;; the Screen's ports, #x20 to #x2F: a DEO has put its byte on the page already
(defdevice vv-screen :size 16 :width 8 :rest (uxn-dev8 (+ #x20 off)))
(defdevreg vv-screen width   #x3 :access :wo :keep 0
  :write ((screen-resize (logand (uxn-dev16 #x22) #xfff) (logand *screen-h* #xfff))))
(defdevreg vv-screen height  #x5 :access :wo :keep 0
  :write ((screen-resize (logand *screen-w* #xfff) (logand (uxn-dev16 #x24) #xfff))))
(defdevreg vv-screen auto    #x6 :access :wo :keep 0
  :write ((let ((a (uxn-dev8 #x26)))
            (setq *rmx* (logand a 1) *rmy* (logand a 2) *rma* (ash (logand a 4) 1) *rml* (ash a -4)
                  *rdx* (ash *rmx* 3) *rdy* (ash *rmy* 2)))))
;; x, y and addr: a DEI of the high byte gives it and puts the low one on the page; a DEO of the low byte takes both
(defdevreg vv-screen x-high  #x8 :keep 0 :read-acts t
  :read (progn (uxn-set-dev8 #x29 *rx*) (logand (ash *rx* -8) #xff)))
(defdevreg vv-screen x-low   #x9 :access :wo :keep 0 :write ((setq *rx* (sext 16 (uxn-dev16 #x28)))))
(defdevreg vv-screen y-high  #xA :keep 0 :read-acts t
  :read (progn (uxn-set-dev8 #x2b *ry*) (logand (ash *ry* -8) #xff)))
(defdevreg vv-screen y-low   #xB :access :wo :keep 0 :write ((setq *ry* (sext 16 (uxn-dev16 #x2a)))))
(defdevreg vv-screen a-high  #xC :keep 0 :read-acts t
  :read (progn (uxn-set-dev8 #x2d *ra*) (ash *ra* -8)))
(defdevreg vv-screen a-low   #xD :access :wo :keep 0 :write ((setq *ra* (uxn-dev16 #x2c))))
(defdevreg vv-screen pixel   #xE :access :wo :keep 0 :write ((screen-pixel-deo)))
(defdevreg vv-screen sprite  #xF :access :wo :keep 0 :write ((screen-sprite-deo)))
(define-device-access vv-screen)

(defun screen-out (port)
  (declare (type u8 port))
  (when (= (logand port #xf0) #x20) (vv-screen-write (logand port 15) 0))
  nil)

(defun screen-in (port)
  "the Screen's DEI at PORT"
  (declare (type u8 port))
  (if (= (logand port #xf0) #x20) (vv-screen-read (logand port 15)) (uxn-dev8 port)))
