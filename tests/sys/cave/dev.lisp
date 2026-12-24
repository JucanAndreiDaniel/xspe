;;;; dev.lisp - CAVE 1st-Gen hardware unit tests: one tilemap, sprites, palette, inputs and the MSM6295 on the board's map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~X want ~X~%" name got want)))

(defun run-tests ()
  (setq *audio-on* 0)
  (cave-power-on)
  ;; 1. Palette RAM (1=Red, 2=Green, 3=Blue)
  (cave-write16 #x500002 #x7C00)
  (cave-write16 #x500004 #x03E0)
  (cave-write16 #x500006 #x001F)
  ;; 2. Tile #1 (color 1) in BG0 (0,0) and Sprite #1 (color 2) at (32,16)
  (dotimes (i 32) (mem-write 8 (+ +tchr+ 32 i) #x11))
  (dotimes (i 128) (mem-write 8 (+ +schr+ 128 i) #x22))
  (cave-write16 #x300000 #x0000) (cave-write16 #x300002 #x0001)
  (cave-write16 #x200000 #x0000) (cave-write16 #x200002 #x0001)
  (cave-write16 #x200004 #x0020) (cave-write16 #x200006 #x0010)
  (cave-video-render)
  (chk "tile-red" (cave-pixel 2 2) #xFF0000)
  (chk "spr-grn"  (cave-pixel 36 20) #x00FF00)
  (chk "bg-blk"   (cave-pixel 200 100) #x000000)

  ;; 3. Layer control at 400000h, inputs at 600000h
  (cave-write16 #x400000 #x0123) (cave-write16 #x400002 #x0045)
  (chk "scroll" (logior (ash (aref *vid-regs* 0) 16) (aref *vid-regs* 1)) #x01230045)
  (cave-write16 #x400000 0) (cave-write16 #x400002 0)
  (setq *in0* #xFFFE *in1* #x7FFF)
  (chk "in0" (cave-read16 #x600000) #xFFFE)
  (chk "in1" (cave-read16 #x600002) #x7FFF)

  ;; 4. MSM6295 at 800001h: phrase 1, 000010h to 00003Fh, eight samples up and eight down
  (mem-write 8 (+ +adpcm+ 10) #x10) (mem-write 8 (+ +adpcm+ 13) #x3F)
  (dotimes (i 48) (mem-write 8 (+ +adpcm+ 16 i) (if (< (logand i 7) 4) #x77 #xFF)))
  (setq *adpcm-size* 64)
  (msm-set-rom +adpcm+ *adpcm-size*)
  (cave-write8 #x800001 #x81) (cave-write8 #x800001 #x10)
  (chk "playing" (cave-read8 #x800001) 1)
  (let ((last 0) (changes 0))
    (dotimes (i 200)
      (cave-audio-advance +line-clocks+)
      (let ((v (msm-sample)))
        (when (/= v last) (setq changes (+ changes 1) last v))))
    (chk "audio-nz" (if (> *audio-nonzero* 0) 1 0) 1)
    (chk "tone moves" (if (> changes 20) 1 0) 1))
  (chk "done" (cave-read8 #x800001) 0)

  ;; an image that is longer than the board's ROM is refused, not cut
  (let ((buf (stage-alloc #x80010)))
    (chk "flat 512K" (rom-load-bytes buf #x80000) 0)
    (chk "flat longer" (rom-load-bytes buf #x80001) -1)
    (dotimes (i 20) (mem-write 8 (+ buf i) 0))
    (mem-write 8 buf #x43) (mem-write 8 (+ buf 1) #x41) (mem-write 8 (+ buf 2) #x56) (mem-write 8 (+ buf 3) #x45)
    (mem-write 8 (+ buf 10) 1)                                       ; 64 KiB of tiles
    (chk "tiles 64K" (rom-load-bytes buf #x10014) 0)
    (mem-write 8 (+ buf 8) 1)
    (chk "tiles longer" (rom-load-bytes buf #x10015) -1))

  (format t "cave_dev: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cave_dev failed")))

(run-tests)
