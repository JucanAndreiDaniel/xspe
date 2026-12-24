;;;; loader.lisp - CAVE flat 68000 P-ROM and CAVE multi-ROM bundle loader.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

(defun cave-rd-le32 (buf off)
  (declare (type u32 buf off))
  (logior (mem-read 8 (+ buf off))
          (ash (mem-read 8 (+ buf off 1)) 8)
          (ash (mem-read 8 (+ buf off 2)) 16)
          (ash (mem-read 8 (+ buf off 3)) 24)))

(defmacro cave-fits (name n room &optional (board room))
  "true when a ROM of N bytes is not longer than the ROOM this emulator has for it (the BOARD's has BOARD bytes); else a
   word about it"
  `(cond ((<= ,n ,room) t)
         (t (say 0 ,(format nil "cave: the ~A ROM is " name) (udec ,n)
                 ,(if (= room board)
                      (format nil " bytes, the board holds ~D" board)
                      (format nil " bytes, this emulator has room for ~D (the board holds ~D)" room board)))
            nil)))

(defun rom-load-bytes (buf n)
  "load a flat 68000 P-ROM or 'CAVE' bundle (68K + Tile GFX + Sprite GFX + ADPCM ROM)"
  (declare (type u32 buf n))
  (setq *prom-size* 0 *tchr-size* 0 *schr-size* 0 *adpcm-size* 0)
  (dotimes (i #x10000) (mem-write 8 (+ +tchr+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +schr+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +adpcm+ i) 0))
  (when (< n 8) (return-from rom-load-bytes -1))
  (if (and (>= n 20)
           (= (mem-read 8 buf) #x43)         ; 'C'
           (= (mem-read 8 (+ buf 1)) #x41)   ; 'A'
           (= (mem-read 8 (+ buf 2)) #x56)   ; 'V'
           (= (mem-read 8 (+ buf 3)) #x45))  ; 'E'
      (let* ((l68k (cave-rd-le32 buf 4))
             (ltil (cave-rd-le32 buf 8))
             (lspr (cave-rd-le32 buf 12))
             (ladp (cave-rd-le32 buf 16))
             (p (+ buf 20)))
        (declare (type u32 l68k ltil lspr ladp p))
        (unless (and (cave-fits "68K" l68k #x80000) (cave-fits "tile" ltil #x10000 #x80000)
                     (cave-fits "sprite" lspr #x10000 #x100000) (cave-fits "ADPCM" ladp #x10000 #x40000)
                     (>= n (+ 20 l68k ltil lspr ladp)))
          (return-from rom-load-bytes -1))
        (dotimes (i l68k) (mem-write 8 (+ +prom+ i) (mem-read 8 (+ p i))))
        (setq p (+ p l68k) *prom-size* l68k)
        (dotimes (i ltil) (mem-write 8 (+ +tchr+ i) (mem-read 8 (+ p i))))
        (setq p (+ p ltil) *tchr-size* ltil)
        (dotimes (i lspr) (mem-write 8 (+ +schr+ i) (mem-read 8 (+ p i))))
        (setq p (+ p lspr) *schr-size* lspr)
        (dotimes (i ladp) (mem-write 8 (+ +adpcm+ i) (mem-read 8 (+ p i))))
        (setq *adpcm-size* ladp)
        0)
      (progn
        (unless (cave-fits "68K" n #x80000) (return-from rom-load-bytes -1))
        (dotimes (i n) (mem-write 8 (+ +prom+ i) (mem-read 8 (+ buf i))))
        (setq *prom-size* n)
        0)))

(defun rom-load (arg)
  (declare (type u32 arg))
  (let ((buf (stage-alloc #x180000)))
    (declare (type u32 buf))
    (arg-file-load (size arg buf 8 #x180000) "run" "CAVE ROM image"
      (rom-load-bytes buf size))))
