;;;; ga.lisp - Amstrad CPC Gate Array: 27-colour hardware palette, Modes 0/1/2
;;;;           640x200 scanout, 52-line HSync IRQ divider and RAM/ROM banking.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cpc)

(declaim (type (simple-array u32 (32)) *ga-hw-rgb*)
         (type (simple-array u8 (17)) *ga-ink*)
         (type (simple-array u32 (128000)) *cpc-fb*)
         (type u8 *ga-pen* *ga-irq-cnt* *ga-irq-req* *ga-prev-vsync*))

;; Authentic Amstrad CPC 32-entry hardware colour lookup (#x00RRGGBB, 27 unique colours)
(defparameter *ga-hw-rgb*
  (make-array 32 :element-type 'u32
              :initial-contents
              '(#x808080 #x808080 #x00FF80 #xFFFF80 #x000080 #xFF0080 #x008080 #xFF8080
                #xFF0080 #xFFFF80 #xFFFF00 #xFFFFFF #xFF0000 #xFF00FF #xFF8000 #xFF80FF
                #x000080 #x00FF80 #x00FF00 #x00FFFF #x000000 #x0000FF #x008000 #x0080FF
                #x800080 #x80FF80 #x80FF00 #x80FFFF #x800000 #x8000FF #x808000 #x8080FF)))

(defparameter *ga-ink* (make-array 17 :element-type 'u8 :initial-element #x14))
(defparameter *cpc-fb* (make-array 128000 :element-type 'u32 :initial-element 0))

(defparameter *ga-pen* 0)
(defparameter *ga-irq-cnt* 0)
(defparameter *ga-irq-req* 0)
(defparameter *ga-prev-vsync* 0)

(defun ga-reset ()
  "reset Gate Array pens, mode/ROM config, RAM banking and 52-line IRQ divider"
  (dotimes (i 17) (setf (aref *ga-ink* i) #x14)) ; default black
  (setf (aref *ga-ink* 0) #x04           ; blue paper
        (aref *ga-ink* 1) #x0A           ; bright yellow ink
        (aref *ga-ink* 2) #x13           ; bright cyan
        (aref *ga-ink* 3) #x0C           ; bright red
        (aref *ga-ink* 16) #x04)         ; blue border
  (dotimes (i 128000) (setf (aref *cpc-fb* i) 0))
  (setq *ga-pen* 0 *ga-rmr* #x01 *ga-mmr* 0
        *ga-irq-cnt* 0 *ga-irq-req* 0 *ga-prev-vsync* 0)
  nil)

;; bits 7..6 of the byte written to 7Fxx say which of the four it is for (GA-WRITE)
(defdevice ga-reg :size 4 :width 8)
(defdevreg ga-reg pen  0 :access :wo :keep 0 :write ((setq *ga-pen* (if (logbitp 4 v) 16 (logand v #x0F)))))
(defdevreg ga-reg ink  1 :access :wo :keep #x1F :place (aref *ga-ink* *ga-pen*))
;; reset: mode 1 (320x200, 4 colours), ROMs enabled
(defdevreg ga-reg rmr  2 :access :wo :var *ga-rmr* :reset #x01 :keep #x0F
  :write ((when (logbitp 4 v) (setq *ga-irq-cnt* 0))))
(defdevreg ga-reg mmr  3 :access :wo :var *ga-mmr* :keep #x3F) ; RAM banking: 0 is the linear 64 KiB
(define-device-access ga-reg)

(defun ga-write (v)
  "write byte V to Gate Array (I/O 7Fxx): bits 7..6 select Pen/Ink/Mode-ROM/RAM-bank"
  (declare (type u8 v))
  (ga-reg-write (ash v -6) v))

(defun ga-tick-line ()
  "advance Gate Array 52-line HSync interrupt divider by one scanline"
  (let ((vs (crtc-vsync-p)))
    (declare (type u8 vs))
    (setq *ga-irq-cnt* (+ *ga-irq-cnt* 1))
    (when (>= *ga-irq-cnt* 52)
      (setq *ga-irq-cnt* 0 *ga-irq-req* 1))
    ;; Falling/leading VSync synchronization (standard CPC 2-line delay simplified cleanly)
    (when (and (= *ga-prev-vsync* 0) (= vs 1))
      (when (>= *ga-irq-cnt* 32)
        (setq *ga-irq-req* 1))
      (setq *ga-irq-cnt* 0))
    (setq *ga-prev-vsync* vs))
  nil)

(defun ga-render-line (y)
  "render display scanline Y (0..199) into 640x200 RGB framebuffer from CRTC MA/RA and Base 64K RAM"
  (declare (type u16 y))
  (when (< y +screen-h+)
    (let* ((row-off (* y +screen-w+))
           (border (aref *ga-hw-rgb* (aref *ga-ink* 16)))
           (mode (logand *ga-rmr* 3))
           (disp (crtc-disp-p))
           (hdisp (min 40 (crtc-hdisp)))
           (ma *crtc-ma*)
           (ra (logand *crtc-ra* 7))
           (page (ash (logand ma #x3000) 2))
           (ra-off (ash ra 11)))
      (declare (type u32 row-off border page ra-off)
               (type u8 mode disp hdisp ra)
               (type u16 ma))
      ;; Fill scanline with border colour first
      (dotimes (x +screen-w+)
        (setf (aref *cpc-fb* (+ row-off x)) border))
      (when (= disp 1)
        (dotimes (col hdisp)
          (let* ((cma (logand (+ ma col) #x03FF))
                 (vaddr (logior page ra-off (ash cma 1))))
            (declare (type u16 cma) (type u32 vaddr))
            (dotimes (sub 2)
              (let* ((b (mem-read 8 (+ +ram+ (logand (+ vaddr sub) #xFFFF))))
                     (xbase (+ (* col 16) (* sub 8))))
                (declare (type u8 b) (type u32 xbase))
                (cond
                  ((= mode 0)
                   ;; Mode 0: 2 pixels/byte (16-colour), stretched 4x -> 8 output pixels
                   (let* ((p0 (logior (if (logbitp 7 b) 1 0)
                                      (if (logbitp 3 b) 2 0)
                                      (if (logbitp 5 b) 4 0)
                                      (if (logbitp 1 b) 8 0)))
                          (p1 (logior (if (logbitp 6 b) 1 0)
                                      (if (logbitp 2 b) 2 0)
                                      (if (logbitp 4 b) 4 0)
                                      (if (logbitp 0 b) 8 0)))
                          (c0 (aref *ga-hw-rgb* (aref *ga-ink* p0)))
                          (c1 (aref *ga-hw-rgb* (aref *ga-ink* p1))))
                     (declare (type u8 p0 p1) (type u32 c0 c1))
                     (dotimes (k 4)
                       (setf (aref *cpc-fb* (+ row-off xbase k)) c0
                             (aref *cpc-fb* (+ row-off xbase 4 k)) c1))))
                  ((= mode 1)
                   ;; Mode 1: 4 pixels/byte (4-colour), stretched 2x -> 8 output pixels
                   (dotimes (p 4)
                     (let* ((hi (if (logbitp (- 7 p) b) 1 0))
                            (lo (if (logbitp (- 3 p) b) 2 0))
                            (colr (aref *ga-hw-rgb* (aref *ga-ink* (logior hi lo)))))
                       (declare (type u8 hi lo) (type u32 colr))
                       (setf (aref *cpc-fb* (+ row-off xbase (* p 2))) colr
                             (aref *cpc-fb* (+ row-off xbase (* p 2) 1)) colr))))
                  (t
                   ;; Mode 2: 8 pixels/byte (2-colour), 1x -> 8 output pixels
                   (dotimes (p 8)
                     (let* ((idx (if (logbitp (- 7 p) b) 1 0))
                            (colr (aref *ga-hw-rgb* (aref *ga-ink* idx))))
                       (declare (type u8 idx) (type u32 colr))
                       (setf (aref *cpc-fb* (+ row-off xbase p)) colr))))))))))))
  nil)

(defun ga-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (aref *cpc-fb* (+ (* y +screen-w+) x))
      0))
