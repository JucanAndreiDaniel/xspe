;;;; loader.lisp - CPS-1 bundle ("CPS1" header: 68k + Z80 + GFX + ADPCM) & raw P-ROM loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cps1)

(defun read-be32 (addr)
  (declare (type u32 addr))
  (logior (ash (mem-read 8 addr) 24)
          (ash (mem-read 8 (+ addr 1)) 16)
          (ash (mem-read 8 (+ addr 2)) 8)
          (mem-read 8 (+ addr 3))))

(defun cps-bundle-magic-p (src n)
  (declare (type u32 src n))
  (if (and (>= n 20)
           (= (mem-read 8 (+ src 0)) #x43)  ; C
           (= (mem-read 8 (+ src 1)) #x50)  ; P
           (= (mem-read 8 (+ src 2)) #x53)  ; S
           (= (mem-read 8 (+ src 3)) #x31)) ; 1
      1
      0))

(defun cps-load-bytes (src n)
  "load a tagged CPS1 bundle (68k/Z80/GFX/ADPCM sections) or a raw 68000 Program ROM"
  (declare (type u32 src n))
  (setq *prom-size* 0 *srom-size* 0 *gfx-size* 0 *adpcm-size* 0)
  (if (= n 0)
      (progn (say 0 "cps1: empty image") 1)
      (if (= (cps-bundle-magic-p src n) 1)
          (let* ((p-len (min +prom-max+ (read-be32 (+ src 4))))
                 (s-len (min +srom-max+ (read-be32 (+ src 8))))
                 (g-len (min +gfxrom-max+ (read-be32 (+ src 12))))
                 (a-len (min +adpcm-max+ (read-be32 (+ src 16))))
                 (off 20))
            (declare (type u32 p-len s-len g-len a-len off))
            (when (<= (+ off p-len) n)
              (dotimes (i p-len) (mem-write 8 (+ +prom+ i) (mem-read 8 (+ src off i))))
              (setq *prom-size* p-len off (+ off p-len)))
            (when (<= (+ off s-len) n)
              (dotimes (i s-len) (mem-write 8 (+ +srom+ i) (mem-read 8 (+ src off i))))
              (setq *srom-size* s-len off (+ off s-len)))
            (when (<= (+ off g-len) n)
              (dotimes (i g-len) (mem-write 8 (+ +gfxrom+ i) (mem-read 8 (+ src off i))))
              (setq *gfx-size* g-len *gfx-gen* (wrap 32 (+ *gfx-gen* 1)) off (+ off g-len)))
            (when (<= (+ off a-len) n)
              (dotimes (i a-len) (mem-write 8 (+ +adpcm+ i) (mem-read 8 (+ src off i))))
              (setq *adpcm-size* a-len))
            0)
          (let ((len (min +prom-max+ n)))
            (declare (type u32 len))
            (dotimes (i len) (mem-write 8 (+ +prom+ i) (mem-read 8 (+ src i))))
            (setq *prom-size* len)
            0))))

(defun cps-load (arg)
  (declare (type u32 arg))
  (let ((buf (stage-alloc #x880020)))
    (declare (type u32 buf))
    (arg-file-load (size arg buf 1 #x880020) "run" "CPS-1 bundle or 68000 P-ROM"
      (cps-load-bytes buf size))))
