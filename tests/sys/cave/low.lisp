;;;; low.lisp - CAVE 68000 + MSM6295 evaluated & lowered to C99.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

(declaim (type (simple-array u16 (62)) *cave-68k*))

(defparameter *cave-68k*
  (make-array 62 :element-type 'u16 :initial-contents
    '(;; 0100h: Palette 1=Red, 2=Green, 3=Blue (500000h)
      #x33FC #x7C00 #x0050 #x0002
      #x33FC #x03E0 #x0050 #x0004
      #x33FC #x001F #x0050 #x0006
      ;; Layer 0 (0,0) = tile 1, pal 0 (300000h)
      #x33FC #x0000 #x0030 #x0000
      #x33FC #x0001 #x0030 #x0002
      ;; Sprite 0 = pal 0, code 1, x=48, y=24 (200000h)
      #x33FC #x0000 #x0020 #x0000
      #x33FC #x0001 #x0020 #x0002
      #x33FC #x0030 #x0020 #x0004
      #x33FC #x0018 #x0020 #x0006
      ;; MSM6295 (800001h): phrase 1 on channel 0, full volume
      #x13FC #x0081 #x0080 #x0001
      #x13FC #x0010 #x0080 #x0001
      ;; Sentinel CA7Eh -> 100000h, IRQ counter 0 -> 100002h
      #x33FC #xCA7E #x0010 #x0000
      #x33FC #x0000 #x0010 #x0002
      ;; Unmask IRQ & STOP loop
      #x46FC #x2000 #x4E72 #x2000 #x60FA
      0)))

(define-entry main "main" ()
  (setq *audio-on* 0)
  (let ((buf (stage-alloc #x1000)))
    (declare (type u32 buf))
    (dotimes (i #x1000) (mem-write 8 (+ buf i) 0))
    ;; CAVE bundle: 20 B header + 512 B 68K + 64 B Tile GFX + 256 B Sprite GFX + 64 B ADPCM
    (mem-write 8 (+ buf 0) #x43) (mem-write 8 (+ buf 1) #x41)
    (mem-write 8 (+ buf 2) #x56) (mem-write 8 (+ buf 3) #x45)
    (mem-write 8 (+ buf 4) #x00) (mem-write 8 (+ buf 5) #x02) ; 512 B 68K
    (mem-write 8 (+ buf 8) 64)                                ; 64 B Tile GFX
    (mem-write 8 (+ buf 12) #x00) (mem-write 8 (+ buf 13) #x01) ; 256 B Sprite GFX
    (mem-write 8 (+ buf 16) 64)                               ; 64 B ADPCM
    ;; phrase 1 (header at 8): 000010h to 00003Fh, eight samples up and eight down
    (let ((a (+ buf 20 512 64 256)))
      (declare (type u32 a))
      (mem-write 8 (+ a 10) #x10) (mem-write 8 (+ a 13) #x3F)
      (dotimes (i 48) (mem-write 8 (+ a 16 i) (if (< (logand i 7) 4) #x77 #xFF))))
    ;; 68K vectors: SSP=0010F000, PC=00000100, Level 1 (064h)=000001C0
    (let ((p (+ buf 20)))
      (declare (type u32 p))
      (mem-write 8 (+ p 1) #x10) (mem-write 8 (+ p 2) #xF0)
      (mem-write 8 (+ p 6) #x01) (mem-write 8 (+ p 7) #x00)
      (mem-write 8 (+ p #x66) #x01) (mem-write 8 (+ p #x67) #xC0)
      (dotimes (i 62)
        (let ((w (aref *cave-68k* i)))
          (mem-write 8 (+ p #x100 (* i 2)) (ash w -8))
          (mem-write 8 (+ p #x100 (* i 2) 1) (logand w #xFF))))
      ;; Level 1 ISR at 01C0h: ADDQ.W #1, ($100002).L; RTE
      (mem-write 8 (+ p #x1C0) #x52) (mem-write 8 (+ p #x1C1) #x79)
      (mem-write 8 (+ p #x1C2) #x00) (mem-write 8 (+ p #x1C3) #x10)
      (mem-write 8 (+ p #x1C4) #x00) (mem-write 8 (+ p #x1C5) #x02)
      (mem-write 8 (+ p #x1C6) #x4E) (mem-write 8 (+ p #x1C7) #x73))
    (dotimes (i 32) (mem-write 8 (+ buf 20 512 32 i) #x11))
    (dotimes (i 128) (mem-write 8 (+ buf 20 512 64 128 i) #x22))
    (let ((rc (rom-load-bytes buf (+ 20 512 64 256 64))))
      (declare (type s32 rc))
      (say 0 "rom rc " (udec rc))))
  (cave-power-on)
  (setq *hash-every* 1)
  (dotimes (f 2)
    (setq *frame-limit* (+ *frames* 1) *cave-stop* 0)
    (cave-run))
  (say 0 "frames " (udec *frames*)
       ", sentinel " (hex (cave-peek16 #x100000) 4)
       ", irqs " (udec (cave-peek16 #x100002))
       ", audio-nz " (udec (if (> *audio-nonzero* 0) 1 0)))
  (say 0 "pixels tile " (hex (cave-pixel 2 2) 6)
       " spr " (hex (cave-pixel 52 28) 6)
       " bg " (hex (cave-pixel 200 100) 6)))
