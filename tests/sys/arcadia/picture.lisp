;;;; picture.lisp - random states of the Signetics 2637 UVI (tests/grv/picstates.lisp), written through the bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.arcadia)

(define-picture-states arcadia-picture
  :size (128 208) :states 24
  :state ((k)
          (setq *audio-on* 0)
          (arc-power-on 1)
          ;; screen RAM rows 0..12 (1800h..18CFh) and rows 13..25 (1A00h..1ACFh)
          (dotimes (i #xD0)
            (arc-write8 (+ #x1800 i) (logand (random-bits) #xFF))
            (arc-write8 (+ #x1A00 i) (logand (random-bits) #xFF)))
          ;; 8 UDGs at 1980h..19BFh
          (dotimes (i 64)
            (arc-write8 (+ #x1980 i) (logand (random-bits) #xFF)))
          ;; 4 sprites Y/X at 18F0h..18F7h (some overlapping, some near edges, some offscreen)
          (let ((base-y (random-below 180)) (base-x (random-below 112)))
            (declare (type u32 base-y base-x))
            (dotimes (s 4)
              (arc-write8 (+ #x18F0 (* s 2))
                          (logand (random-of (random-below 208) (+ base-y (random-below 10)) 204 #xFF) #xFF))
              (arc-write8 (+ #x18F1 (* s 2))
                          (logand (random-of (random-below 128) (+ base-x (random-below 6)) 124 200) #xFF))))
          ;; UVI colour and control registers (hi-res/low-res, double-height sprites)
          (arc-write8 #x18F8 (logior (if (= (logand k 1) 0) #x80 0) (logand (random-bits) #x7F)))
          (arc-write8 #x18F9 (logand (random-bits) #x7F))
          (arc-write8 #x18FD (if (= (logand k 2) 0) #x02 #x00)))
  :line ((y) (when (= y 0) (arc-uvi-render)))
  :pixel ((x y) (arc-uvi-pixel x y))
  :also ((mem-read 8 (+ +uvi-ram+ #xFF))))
