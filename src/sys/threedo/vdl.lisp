;;;; vdl.lisp - 3DO Video Display List (VDL) parser, CLUT and 320x240 RGB555 scan-out.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Supports:
;;;; - Direct 320x240 linear 16-bit RGB555 (0RRRRRGGGGGBBBBB) from VRAM ($00200000) or VDLPTR
;;;; - VDL chain mode (DISPCTL bit 1 = 1 or MCTL bit 5 = 1 with VDLPTR != 0):
;;;;     word 0 (DMA_CTRL): bits 8..0 = line count, bits 14..9 = extra command words,
;;;;                        bit 17 = use current FB, bit 23 = LRFORM (2-row interleaved)
;;;;     word 1 (CUR_FB):   framebuffer physical address in DRAM/VRAM
;;;;     word 2 (PREV_FB):  previous framebuffer address
;;;;     word 3 (NEXT_VDL): next VDL physical address (0 terminates)
;;;;     command words:
;;;;       bit 31 = 0:         CLUT load (bits 28..24 index, 23..16 R, 15..8 G, 7..0 B)
;;;;       bits 31..29 = #b110: background colour (#x00RRGGBB in bits 23..0)

(in-package :sys.threedo)

(declaim (type (simple-array u32 (32)) *vdl-clut*)
         (type (simple-array u8 (1)) *vdl-clut-marks*)
         (type u32 *vdl-bg-rgb* *vdl-line-mode* *vdl-line-src* *vdl-line-bg*
               *vdl-line-bottom* *vdl-page-lo* *vdl-page-hi*))

(defparameter *vdl-clut* (make-array 32 :element-type 'u32 :initial-element 0))
(defparameter *vdl-clut-marks* (make-array 1 :element-type 'u8 :initial-element 1))
(defparameter *vdl-bg-rgb* 0)
(defparameter *vdl-line-mode* 0)
(defparameter *vdl-line-src* 0)
(defparameter *vdl-line-bg* 0)
(defparameter *vdl-line-bottom* 0)
(defparameter *vdl-page-lo* 768)
(defparameter *vdl-page-hi* 0)
(define-run-variables *vdl-clut-marks* *vdl-line-mode* *vdl-line-src* *vdl-line-bg*
  *vdl-line-bottom* *vdl-page-lo* *vdl-page-hi*)

(defun vdl-mem-word (i)
  "big-endian 32-bit word I of the 3 MiB DRAM+VRAM space"
  (declare (type u32 i))
  (if (< i 524288)
      (mem-read 32 (+ +dram+ (ash i 2)) :be)
      (mem-read 32 (+ +vram+ (ash (- i 524288) 2)) :be)))

(define-picture-rows vdl-rows
  :isa isa.vdlvid:screen :step isa.vdlvid:screen-step :state (isa.vdlvid:make-screen)
  :size (+screen-w+ +screen-h+)
  :x isa.vdlvid::x :y isa.vdlvid::y :colour isa.vdlvid::rgb
  :program (1 k *vdl-line-mode*)
  :values ((isa.vdlvid::src *vdl-line-src*)
           (isa.vdlvid::bg *vdl-line-bg*)
           (isa.vdlvid::bottom *vdl-line-bottom*))
  :memories ((isa.vdlvid::mem 786432 i (vdl-mem-word i)
                              :page 1024 :copies 768
                              :seen (p (and (>= p *vdl-page-lo*) (<= p *vdl-page-hi*))))
             (isa.vdlvid::clut 32 i (aref *vdl-clut* i)
                               :page 32 :marks *vdl-clut-marks* :copies 64)))

(defun vdl-latch-line (y mode src bg bottom)
  "latch scanline Y for CPU and GPU presentation"
  (declare (type u32 y mode src bg bottom))
  (let ((clamped (if (< src #x00300000) src #x00300000)))
    (declare (type u32 clamped))
    (setq *vdl-line-mode* mode
          *vdl-line-src* clamped
          *vdl-line-bg* (logand bg #xFFFFFF)
          *vdl-line-bottom* (logand bottom 1))
    (cond
      ((or (= mode isa.vdlvid:+mode-fill+) (>= clamped #x00300000))
       (setq *vdl-page-lo* 768 *vdl-page-hi* 0))
      ((= mode isa.vdlvid:+mode-linear+)
       (let ((a0 (logand clamped #xFFFFFFFE)))
         (declare (type u32 a0))
         (setq *vdl-page-lo* (ash a0 -12)
               *vdl-page-hi* (ash (+ a0 638) -12))))
      (t
       (let ((a0 (logand clamped #xFFFFFFFC)))
         (declare (type u32 a0))
         (setq *vdl-page-lo* (ash a0 -12)
               *vdl-page-hi* (ash (+ a0 1276) -12)))))
    (vdl-rows-line y))
  nil)

(defun vdl-reset-clut ()
  "load linear 5-bit-to-8-bit identity ramp into VDL CLUT"
  (dotimes (i 32)
    (let ((v (logior (ash i 3) (ash i -2))))
      (declare (type u8 v))
      (setf (aref *vdl-clut* i) (logior (ash v 16) (ash v 8) v))))
  (setf (aref *vdl-clut-marks* 0) 1)
  (setq *vdl-bg-rgb* 0)
  nil)

(defun vdl-power-on ()
  (vdl-reset-clut)
  (dotimes (y +screen-h+)
    (vdl-latch-line y isa.vdlvid:+mode-fill+ 0 0 0))
  nil)

(defun vdl-rgb555 (p)
  "convert 16-bit RGB555 (0RRRRRGGGGGBBBBB) through the VDL CLUT to #x00RRGGBB"
  (declare (type u16 p))
  (let* ((ri (logand (ash p -10) 31))
         (gi (logand (ash p -5) 31))
         (bi (logand p 31))
         (r (logand (ash (aref *vdl-clut* ri) -16) #xFF))
         (g (logand (ash (aref *vdl-clut* gi) -8) #xFF))
         (b (logand (aref *vdl-clut* bi) #xFF)))
    (declare (type u8 ri gi bi r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun vdl-mem-read32 (addr)
  "DMA 32-bit big-endian read from DRAM or VRAM"
  (declare (type u32 addr))
  (let ((a (logand addr #xFFFFFFFC)))
    (declare (type u32 a))
    (cond
      ((< (+ a 3) +dram-size+) (mem-read 32 (+ +dram+ a) :be))
      ((and (>= a #x00200000) (< (+ a 3) #x00300000))
       (mem-read 32 (+ +vram+ (- a #x00200000)) :be))
      (t 0))))

(defun vdl-render-frame ()
  "latch the 320x240 frame from VDL chain or direct VRAM framebuffer"
  (if (= (logand *clio-dispctl* 1) 0)
      (dotimes (y +screen-h+) (vdl-latch-line y isa.vdlvid:+mode-fill+ 0 0 0))
      (let ((head (if (/= *clio-vdlptr* 0) *clio-vdlptr* *vdl-head*))
            (vdl-on (or (/= (logand *clio-dispctl* 2) 0)
                        (/= (logand *madam-mctl* #x20) 0))))
        (declare (type u32 head))
        (if (and vdl-on (/= head 0))
            ;; Walk VDL chain up to 240 lines (max 64 VDL nodes safety cap)
            (let ((ptr head) (y 0) (nodes 0))
              (declare (type u32 ptr y nodes))
              (loop while (and (/= ptr 0) (< y +screen-h+) (< nodes 64)) do
                (setq nodes (+ nodes 1))
                (let* ((dma (vdl-mem-read32 ptr))
                       (cur-fb (vdl-mem-read32 (+ ptr 4)))
                       (next-vdl (vdl-mem-read32 (+ ptr 12)))
                       (lines (logand dma #x1FF))
                       (extra (logand (ash dma -9) #x3F))
                       (use-fb (logand (ash dma -17) 1))
                       (lrform (logand (ash dma -23) 1)))
                  (declare (type u32 dma cur-fb next-vdl lines extra)
                           (type u8 use-fb lrform))
                  ;; Apply CLUT and display control command words
                  (dotimes (k extra)
                    (let ((cmd (vdl-mem-read32 (+ ptr 16 (* k 4)))))
                      (declare (type u32 cmd))
                      (cond
                        ((= (logand (ash cmd -31) 1) 0)
                         (let ((idx (logand (ash cmd -24) 31)))
                           (declare (type u8 idx))
                           (setf (aref *vdl-clut* idx) (logand cmd #xFFFFFF)
                                 (aref *vdl-clut-marks* 0) 1)))
                        ((= (logand (ash cmd -29) 7) 6)
                         (setq *vdl-bg-rgb* (logand cmd #xFFFFFF))))))
                  (when (= lines 0) (setq lines (- +screen-h+ y)))
                  (let ((row 0))
                    (declare (type u32 row))
                    (loop while (and (< row lines) (< y +screen-h+)) do
                      (if (= use-fb 1)
                          (if (= lrform 1)
                              (vdl-latch-line y isa.vdlvid:+mode-lrform+
                                              (if (< cur-fb #x00300000)
                                                  (+ cur-fb (* (ash row -1) 1280))
                                                  #x00300000)
                                              *vdl-bg-rgb* (logand row 1))
                              (vdl-latch-line y isa.vdlvid:+mode-linear+
                                              (if (< cur-fb #x00300000)
                                                  (+ cur-fb (* row 640))
                                                  #x00300000)
                                              *vdl-bg-rgb* 0))
                          (vdl-latch-line y isa.vdlvid:+mode-fill+ 0 *vdl-bg-rgb* 0))
                      (setq row (+ row 1) y (+ y 1))))
                  (setq ptr next-vdl)))
              (loop while (< y +screen-h+) do
                (vdl-latch-line y isa.vdlvid:+mode-fill+ 0 *vdl-bg-rgb* 0)
                (setq y (+ y 1))))
            ;; Direct linear 320x240 RGB555 scan-out from HEAD (or VRAM $00200000)
            (let ((fb (if (/= head 0) head #x00200000)))
              (declare (type u32 fb))
              (dotimes (y +screen-h+)
                (vdl-latch-line y isa.vdlvid:+mode-linear+
                                (if (< fb #x00300000) (+ fb (* y 640)) #x00300000)
                                *vdl-bg-rgb* 0))))))
  nil)
