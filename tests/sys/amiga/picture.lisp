;;;; picture.lisp - random states of OCS Denise (tests/grv/picstates.lisp), written through the bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

(define-picture-states amiga-picture
  :size (320 256) :states 24
  :state ((k)
          (amiga-reset)
          ;; bitplane data across several 4 KiB pages of Chip RAM
          (dotimes (p 5)
            (let ((base (+ #x10000 (* p #x2000))))
              (declare (type u32 base))
              (dotimes (i 256)
                (ami-write16 (+ base (* i 2)) (logand (random-bits) #xFFFF)))
              (ami-write16 (+ #xDFF0E0 (* p 4)) (ash base -16))
              (ami-write16 (+ #xDFF0E2 (* p 4)) (logand base #xFFFE))))
          (dotimes (c 32)
            (ami-write16 (+ #xDFF180 (* c 2)) (logand (random-bits) #x0FFF)))
          (ami-write16 #xDFF108 (logand (random-of 0 2 4 #xFFE0 #xFFD8) #xFFFE))
          (ami-write16 #xDFF10A (logand (random-of 0 2 4 #xFFE0 #xFFD8) #xFFFE))
          (let ((bpu (if (= (logand k 7) 7) 0 (random-of 0 1 2 3 4 5 6))))
            (declare (type u32 bpu))
            (ami-write16 #xDFF100 (ash bpu 12)))
          (ami-write16 #xDFF096 (if (= (logand k 7) 6) #x0300 #x8300)))
  :line ((y)
         (when (= (random-below 16) 0)
           (case (random-below 4)
             (0 (ami-write16 (+ #xDFF180 (* (random-below 32) 2)) (logand (random-bits) #x0FFF)))
             (1 (ami-write16 #xDFF100 (ash (random-of 0 1 2 3 4 5 6) 12)))
             (2 (let ((p (random-below 5))
                      (a (logand (+ #x10000 (random-below #x10000)) #xFFFE)))
                  (declare (type u32 p a))
                  (ami-write16 (+ #xDFF0E0 (* p 4)) (ash a -16))
                  (ami-write16 (+ #xDFF0E2 (* p 4)) (logand a #xFFFE))))
             (t (ami-write16 (+ #x10000 (logand (random-below #xA000) #xFFFE)) (logand (random-bits) #xFFFF)))))
         (denise-render-line (+ +vdisp-start+ y)))
  :pixel ((x y) (screen-pixel x y)))
