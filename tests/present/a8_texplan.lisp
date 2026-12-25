;;;; a8_texplan.lisp - GPU-free test (present_a8_texplan_{a610,a830}): each PS3 texture format as the Adreno samples it against the software path's texel.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For each format: its plan onto the chip's formats (A8R-TEX-PLAN), then two textures of random bytes, linear
;;;; with padded rows and Morton, uploaded by A8R-TEX-COPY and read back texel by texel the way the sampler is
;;;; told to (the descriptor's format, swap and swizzle, by that format's own description in
;;;; src/isa/adreno/format.lisp): every channel is SW-TEXEL's, the software path's, which reads guest memory.
;;;; Under the format's own swizzle and one that permutes it with a zero and a one. A codec's blocks (padded rows and
;;;; packed ones) are read back by the shared decoder of the codec the descriptor names. A format with no plan is
;;;; decoded texel by texel as before, and says so.

(in-package :present)

(setq isa.adreno::*kmd-trace* nil isa.adreno::*kmd-maps* nil)
(setf (aref (isa.adreno::kmd-map *a8r-k*) 6) (isa.adreno::host-adreno-map 0 0 65536))

(defun texplan-field (f name off)
  "field NAME of a texel of the host format F at byte OFF of the texture's map: (numerator . denominator), (:f32 . bits),
or the half float's bits"
  (let* ((m (cdr (assoc (aref (isa.adreno::kmd-map *a8r-k*) 6) isa.adreno::*kmd-maps*)))
         (fl (texfmt-field f name)) (n (second fl)) (kind (symbol-name (third fl))) (v 0))
    (loop for (byte . bit) in (core::texfmt-field-bits f name :little) for k from 0
          do (setq v (logior v (ash (ldb (byte 1 bit) (aref m (+ off byte))) k))))
    (cond ((string= kind "UNORM") (cons v (1- (ash 1 n))))
          ((string= kind "SNORM") (let ((top (1- (ash 1 (1- n)))))
                                    (cons (max (- top) (if (logbitp (1- n) v) (- v (ash 1 n)) v)) top)))
          ((and (string= kind "SFLOAT") (= n 32)) (cons :f32 v))
          (t v))))

(defun texplan-block-texel (codec off x y)
  "texel X Y of the 4 x 4 block of CODEC at byte OFF of the texture's map: its four channels"
  (let ((m (cdr (assoc (aref (isa.adreno::kmd-map *a8r-k*) 6) isa.adreno::*kmd-maps*))))
    (flet ((w (k) (loop for i below 4 sum (ash (aref m (+ off (* 4 k) i)) (* 8 i)))))
      (let ((v (cond ((string= codec "BC1_RGBA") (bc1-texel (w 0) (w 1) x y))
                     ((string= codec "BC2") (bc2-texel-words (w 0) (w 1) (w 2) (w 3) x y))
                     ((string= codec "BC3") (bc3-texel-words (w 0) (w 1) (w 2) (w 3) x y))
                     (t (error "no reader of ~A" codec)))))
        (loop for k below 4 collect (cons (ldb (byte 8 (* 8 k)) v) 255))))))

(defun texplan-sample (word swizzle off x y)
  "the four channels the sampler gives texel X Y, its texel or its block at OFF: WORD the descriptor's format and swap,
SWIZZLE its components"
  (let* ((f (texfmt-find (+ #x1A000 word))) (texel (and (tf-codec f) (texplan-block-texel (tf-codec f) off (logand x 3) (logand y 3)))))
    (loop for k below 4
          collect (let ((c (ldb (byte 3 (* 3 k)) swizzle)))
                    (cond ((= c 4) '(0 . 1)) ((= c 5) '(1 . 1))
                          (texel (nth c texel))
                          (t (let ((ch (nth c (tf-channels f)))) (if (integerp ch) (cons ch 1) (texplan-field f ch off)))))))))

(defun texplan-same-p (want bits)
  "is the single BITS the channel WANT: the fraction, to a fiftieth of its step, an f32 word, or the half float of these
bits (a NaN is any NaN: which one the sampler returns is not described)"
  (cond ((and (consp want) (eq (car want) :f32))
         (let ((w (cdr want)))
           (if (> (logand w #x7FFFFFFF) #x7F800000)
               (> (logand bits #x7FFFFFFF) #x7F800000)
               (= bits w))))
        ((consp want) (< (abs (- (* (bits-f32 bits) (float (cdr want) 1.0)) (float (car want) 1.0))) 0.02))
        ((> (logand want #x7FFF) #x7C00) (> (logand bits #x7FFFFFFF) #x7F800000))
        (t (= bits (fcvt :f32 :f16 :rne want)))))

(defun texplan-check (code layout w h pitch swizzle)
  "the texels of a W x H texture that differ"
  (let* ((plan (a8r-tex-plan code)) (bytes (third (tf-block (texfmt-find code)))) (at #x20000)
         (side (first (tf-block (texfmt-find code)))) (cols (ceiling w side))
         (rows (logand (+ (* bytes cols) 63) (lognot 63))) (bad 0))
    (setf (aref *sw-tx-on* 0) 1 (aref *sw-tx-kind* 0) (gfx-code texture-kind d2) (aref *sw-tx-format* 0) code
          (aref *sw-tx-address* 0) at (aref *sw-tx-layout* 0) layout (aref *sw-tx-pitch* 0) pitch
          (aref *sw-tx-width* 0) w (aref *sw-tx-height* 0) h (aref *sw-tx-depth* 0) 1 (aref *sw-tx-levels* 0) 1
          (aref *sw-tx-codec* 0) (sw-codec-of code) (aref *sw-tx-bytes* 0) bytes (aref *sw-tx-edge* 0) 0
          (aref *sw-tx-swizzle* 0) swizzle)
    (a8r-tex-copy 0 cols (ceiling h side) 0 rows plan)
    (dotimes (y h bad)
      (dotimes (x w)
        (let ((v (sw-texel 0 0 w h x y))
              (s (texplan-sample (ldb (byte 10 0) plan) (a8r-tex-swizzle plan swizzle) 
                                (+ (* (floor y side) rows) (* (floor x side) bytes)) x y)))
          (unless (loop for k below 4 always (texplan-same-p (nth k s) (vec4-ref v k)))
            (incf bad)))))))

;; guest memory: bytes of a linear congruence
(let ((r 1))
  (dotimes (i 8192)
    (setq r (logand (+ (* r 1103515245) 12345) #x7FFFFFFF))
    (mem-write 8 (+ #x20000 i) (ldb (byte 8 16) r))))

(let ((bad 0) (planned 0))
  (dolist (f (reverse *texfmts*))
    (when (and (not (tf-host f)) (member :texture (tf-usage f)))
      (let ((plan (a8r-tex-plan (tf-code f))))
        (if (= plan 0)
            (format t "~(~A~): decoded~%" (tf-name f))
            (let* ((row (* (third (tf-block f)) (ceiling 13 (first (tf-block f)))))
                   (d (loop for swizzle in '(#o3210 #o5042)
                            sum (+ (texplan-check (tf-code f) (gfx-code texture-layout linear) 13 5 (+ row 24) swizzle)
                                   ;; a codec's blocks lie in rows alone: packed ones
                                   (texplan-check (tf-code f) (if (tf-codec f) (gfx-code texture-layout linear) (gfx-code texture-layout morton))
                                                  16 8 0 swizzle)))))
              (incf planned) (incf bad d)
              (format t "~(~A~): ~A, ~D bytes reversed, r g b a read ~{~A~^ ~}: ~:[~D texels differ~;same~]~%" (tf-name f)
                      (tf-name (texfmt-find (+ #x1A000 (ldb (byte 10 0) plan)))) (ldb (byte 5 10) plan)
                      (loop for i below 4 collect (nth (ldb (byte 3 (+ 16 (* 3 i))) plan) '(x y z w 0 1)))
                      (= d 0) d))))))
  (when (= planned 0) (error "no guest texture format has a plan: the guest's formats load before src/present/a8raster.lisp"))
  (format t "~D formats sampled as they are, ~D texels differ~%" planned bad))
