;;;; picture.lisp - random states of the Intel 8244/8245 VDC (tests/grv/picstates.lisp), written through the bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.odyssey2)

(define-picture-states odyssey2-picture
  :size (160 200) :states 24
  :state ((k)
          (setq *audio-on* 0)
          (o2-power-on 1)
          ;; select VDC (P1.3 = 0)
          (isa.mcs48::mcs48-io-write8 1 #xF7)
          ;; grid horizontal (C0h..C8h) and vertical (E0h..E9h) masks
          (dotimes (i 9) (isa.mcs48::mcs48-xram-write8 (+ #xC0 i) (logand (random-bits) #xFF)))
          (dotimes (i 10) (isa.mcs48::mcs48-xram-write8 (+ #xE0 i) (logand (random-bits) #xFF)))
          ;; 12 foreground characters (10h..3Fh)
          (let ((cy0 (random-below 180)) (cx0 (random-below 140)))
            (declare (type u32 cy0 cx0))
            (dotimes (i 12)
              (let ((b (+ #x10 (* i 4))))
                (declare (type u32 b))
                (isa.mcs48::mcs48-xram-write8 b (logand (random-of (random-below 196) (+ cy0 (random-below 6)) 195 220) #xFF))
                (isa.mcs48::mcs48-xram-write8 (+ b 1) (logand (random-of (random-below 156) (+ cx0 (random-below 6)) 155 200) #xFF))
                (isa.mcs48::mcs48-xram-write8 (+ b 2) (logand (random-bits) #xFF))
                (isa.mcs48::mcs48-xram-write8 (+ b 3) (logand (random-bits) #xFF)))))
          ;; 4 sprite bitmaps (80h..9Fh) and descriptors (00h..0Fh)
          (dotimes (i 32) (isa.mcs48::mcs48-xram-write8 (+ #x80 i) (logand (random-bits) #xFF)))
          (let ((sy0 (random-below 176)) (sx0 (random-below 136)))
            (declare (type u32 sy0 sx0))
            (dotimes (s 4)
              (let ((b (* s 4)))
                (declare (type u32 b))
                (isa.mcs48::mcs48-xram-write8 b (logand (random-of (random-below 196) (+ sy0 (random-below 8)) 194 220) #xFF))
                (isa.mcs48::mcs48-xram-write8 (+ b 1) (logand (random-of (random-below 156) (+ sx0 (random-below 8)) 152 200) #xFF))
                (isa.mcs48::mcs48-xram-write8 (+ b 2) (logior (logand (random-bits) #x3F) (if (= (random-below 4) 0) 0 #x08))))))
          ;; colour and control registers (A3h, A0h: grid/fg/fill-width combinations)
          (isa.mcs48::mcs48-xram-write8 #xA3 (logand (random-bits) #x7F))
          (isa.mcs48::mcs48-xram-write8 #xA0
            (logior (if (= (logand k 3) 3) 0 #x08)
                    (if (= (logand k 7) 7) 0 #x20)
                    (if (= (logand k 2) 0) #x80 0))))
  :line ((y) (when (= y 0) (o2-vdc-render)))
  :pixel ((x y) (o2-pixel x y)))
