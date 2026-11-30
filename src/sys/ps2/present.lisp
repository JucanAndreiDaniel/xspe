;;;; present.lisp - the PS2's picture: the GS's display circuits read from local memory, shown through the presenter's device layer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; At each vertical blank the picture the GS's read circuits make
;;;; (src/isa/gs/priv.lisp) is read pixel by pixel into staging memory as
;;;; RGBA bytes, when anything that could change it changed (drawing,
;;;; transfers, the display registers). A new picture is hashed (64-bit
;;;; FNV-1a of its bytes: what the tests compare) and, with the presenter
;;;; open, uploaded to an image (src/present/hosts.lisp: an RGBA8 texture,
;;;; the upload buffer, a copy) and shown: in the window, or offscreen
;;;; where --dump-frames writes each as a PPM. The GS draws in software
;;;; (src/isa/gs/draw.lisp): no Vulkan rendering yet (TODO: the GS's
;;;; primitives as Vulkan draws through the abstract state).

(in-package :sys.ps2)

(defconstant +vk-format-r8g8b8a8-unorm+ 37)

(declaim (type (unsigned-byte 32) *pic-buf* *pic-w* *pic-h* *pic-image* *pic-image-w* *pic-image-h* *pic-open*
               *pictures* *pic-log*)
         (type (unsigned-byte 64) *pic-key* *pic-hash*))
(defparameter *pic-buf* 0)               ; staging: 1024 x 1024 RGBA at most
(defparameter *pic-w* 0)
(defparameter *pic-h* 0)
(defparameter *pic-key* 0)               ; what the last picture was made from
(defparameter *pic-hash* 0)
(defparameter *pic-image* 0)             ; the presenter's image, its size
(defparameter *pic-image-w* 0)
(defparameter *pic-image-h* 0)
(defparameter *pic-open* 0)              ; 1: the presenter is open
(defparameter *pictures* 0)              ; pictures made
(defparameter *pic-log* 0)               ; 1: say each picture's hash (--frame-hashes)

(defun ps2-present-open (width height mode)
  (declare (type (unsigned-byte 32) width height mode))
  (let ((r (host-vkp-open width height mode)))
    (when (= r 0) (setq *pic-open* 1))
    r))

(defun ps2-present-close ()
  (when (= *pic-open* 1)
    (host-vkp-close)
    (setq *pic-open* 0))
  nil)

(defun pic-key ()
  "what the picture depends on, folded: drawn pixels, transfers, the display registers"
  (let ((h (logxor (gsm-pixels *gsm*) (ash (gsm-xfers *gsm*) 20))))
    (declare (type (unsigned-byte 64) h))
    (dotimes (k 11)
      (when (or (= k 0) (= k 2) (>= k 7))
        (setq h (wrap 64 (* (logxor h (aref (gsm-priv *gsm*) k)) #x100000001B3)))))
    h))

(defun ps2-picture ()
  "make the picture when it may have changed -> 1 when a new one was made"
  (let ((key (pic-key)))
    (when (and (= key *pic-key*) (/= *pictures* 0))
      (return-from ps2-picture 0))
    (setq *pic-key* key))
  (when (= *pic-buf* 0)
    (setq *pic-buf* (stage-alloc (* 4 1024 1024))))
  (let* ((size (gs-display-size *gsm*)) (w (min 1024 (ldb (byte 16 0) size))) (h (min 1024 (ldb (byte 16 16) size)))
         (hash #xCBF29CE484222325))
    (declare (type (unsigned-byte 64) hash))
    (setq *pic-w* w *pic-h* h)
    (dotimes (y h)
      (dotimes (x w)
        (let ((c (gs-display-pixel *gsm* x y)) (a (+ *pic-buf* (* 4 (+ x (* y w))))))
          ;; bytes R G B A (the opaque picture: alpha 255)
          (let ((rgba (logior (ash (ldb (byte 8 0) c) 24) (ash (ldb (byte 8 8) c) 16) (ash (ldb (byte 8 16) c) 8) #xFF)))
            (mem-write 32 a rgba)
            (setq hash (wrap 64 (* (logxor hash (ldb (byte 24 8) rgba)) #x100000001B3)))))))
    (setq *pic-hash* hash *pictures* (+ *pictures* 1))
    (when (= *pic-log* 1)
      (say 0 "frame " (udec *pictures*) " " (udec w) "x" (udec h) " hash " (hex hash 16))))
  1)

(defun ps2-show ()
  "show the last picture"
  (when (and (= *pic-open* 1) (> *pic-w* 0) (> *pic-h* 0))
    (when (or (/= *pic-image-w* *pic-w*) (/= *pic-image-h* *pic-h*) (= *pic-image* 0))
      (unless (= *pic-image* 0) (host-vkp-image-free *pic-image*))
      (setq *pic-image* (host-vkp-texture *pic-w* *pic-h* 1 1 1 +vk-format-r8g8b8a8-unorm+ 0)
            *pic-image-w* *pic-w* *pic-image-h* *pic-h*))
    (unless (= *pic-image* 0)
      (host-vkp-frame-begin)
      (host-vkp-put-guest 0 *pic-buf* (* 4 *pic-w* *pic-h*) 0)
      (host-vkp-texture-copy *pic-image* 0 0 *pic-w* *pic-h* 1 0)
      (host-vkp-image-use *pic-image* 1)
      (host-vkp-frame-end *pic-image*)))
  nil)

(defun ps2-frame-hash () *pic-hash*)
