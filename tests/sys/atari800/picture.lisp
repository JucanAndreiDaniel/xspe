;;;; picture.lisp - random states of ANTIC/GTIA (tests/grv/picstates.lisp), written through the bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

(define-picture-states atari800-picture
  :size (320 192) :states 24
  :state ((k)
          (setq *os-size* 0 *cart-size* 0)
          (a8-power-on 1)
          ;; populate character font at 2000h..23FFh and screen RAM at 4000h..4FFFh
          (dotimes (i #x400) (a8-write8 (+ #x2000 i) (logand (random-bits) #xFF)))
          (dotimes (i #x1000) (a8-write8 (+ #x4000 i) (logand (random-bits) #xFF)))
          ;; GTIA colours
          (a8-write8 #xD01A (logand (random-bits) #xFF))
          (dotimes (i 3) (a8-write8 (+ #xD016 i) (logand (random-bits) #xFF)))
          ;; Display List at 3000h exercising blank, Mode 2, Mode D, Mode E, Mode F, LMS and JVB
          (let ((dl #x3000) (n (random-of 8 24 48 64)))
            (declare (type u32 dl n))
            (dotimes (s n)
              (let ((kind (random-below 6)))
                (declare (type u32 kind))
                (case kind
                  (0 (a8-write8 dl (ash (random-below 8) 4)) (setq dl (+ dl 1)))
                  (1 (let ((lms (if (= (random-below 2) 0) #x40 0))
                           (m (random-of 2 #xD #xE #xF)))
                       (declare (type u32 lms m))
                       (a8-write8 dl (logior lms m)) (setq dl (+ dl 1))
                       (when (/= lms 0)
                         (let ((a (+ #x4000 (random-below #x800))))
                           (declare (type u32 a))
                           (a8-write8 dl (logand a #xFF))
                           (a8-write8 (+ dl 1) (ash a -8))
                           (setq dl (+ dl 2))))))
                  (2 (a8-write8 dl #x02) (setq dl (+ dl 1)))
                  (3 (a8-write8 dl #x0D) (setq dl (+ dl 1)))
                  (4 (a8-write8 dl #x0E) (setq dl (+ dl 1)))
                  (t (a8-write8 dl #x0F) (setq dl (+ dl 1))))))
            (a8-write8 dl #x41)
            (a8-write8 (+ dl 1) #x00)
            (a8-write8 (+ dl 2) #x30))
          (a8-write8 #xD402 #x00)
          (a8-write8 #xD403 #x30)
          (a8-write8 #xD409 #x20)
          (a8-write8 #xD400 (if (= (logand k 7) 7) #x00 #x22)))
  :line ((y) (when (= y 0) (antic-render-frame)))
  :pixel ((x y) (screen-pixel x y)))
