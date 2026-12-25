;;;; dev.lisp - unit tests for FM Towns Marty memory map, video compositor, I/O ports and loaders.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :tests.towns.dev
  (:use :cl :core :lib :isa.i386 :os.townsos :sys.towns))

(in-package :tests.towns.dev)

(declaim (type u32 *fails*))
(defparameter *fails* 0)

(defun check (name ok)
  (unless ok
    (setq *fails* (+ *fails* 1))
    (host-write-string "FAIL ")
    (host-write-string name)
    (host-newline))
  nil)

(defun pcm (reg v) (hw-port-out (+ #x04F0 reg) 8 v))

(defun pcm-heard (frames)
  "advance by FRAMES frames at 48 kHz -> how many times the left side came up through zero, and frames not zero"
  (setq lib::*got* nil)
  (let ((up 0) (loud 0) (low nil))
    (setq *ticks* (+ *ticks* (floor (* frames +cpu-hz+) 48000)))
    (towns-audio-catch-up)
    (dolist (f (reverse lib::*got*))
      (let ((l (car f)))
        (unless (= (logand l #x7FFFFFFF) 0) (setq loud (+ loud 1)))
        (cond ((logbitp 31 l) (setq low t))
              ((and low (/= l 0)) (setq up (+ up 1) low nil)))))
    (values up loud)))

(defun run-tests ()
  (towns-reset)

  ;; 1. Physical RAM, VRAM, Sprite RAM, CMOS read/write
  (phys-write #x00012340 4 #xCAFEBABE)
  (check "ram-rw" (= (phys-read #x00012340 4) #xCAFEBABE))
  (phys-write (+ +vram-base+ #x100) 2 #x03E0)
  (check "vram-rw" (= (phys-read (+ +vram-base+ #x100) 2) #x03E0))
  (phys-write (+ +sram-base+ #x20) 4 #x11223344)
  (check "sram-rw" (= (phys-read (+ +sram-base+ #x20) 4) #x11223344))
  (phys-write (+ +cmos-base+ 4) 2 #xBEEF)
  (check "cmos-rw" (= (phys-read (+ +cmos-base+ 4) 2) #xBEEF))
  ;; 32-bit VRAM/ROM/boundary-crossing accesses through multi-byte DEFBUSMAP
  (phys-write (+ +vram-base+ #x200) 4 #x89ABCDEF)
  (check "vram-rw32" (= (phys-read (+ +vram-base+ #x200) 4) #x89ABCDEF))
  (setf (aref sys.towns::*font-rom* #x10) #x41 (aref sys.towns::*font-rom* #x11) #x42)
  (phys-write (+ +font-base+ #x10) 2 #xFFFF)
  (check "font-ro16" (= (phys-read (+ +font-base+ #x10) 2) #x4241))
  (phys-write #x003FFFFE 4 #x12345678)
  (check "ram-edge-cross" (and (= (phys-read #x003FFFFE 2) #x5678) (= *unmapped-writes* 2)))
  (setq *unmapped-writes* 0)

  ;; 2. I/O ports: Machine ID, 1 us timer, joypads, CRTC, palette
  (check "id-port" (= (hw-port-in #x0030 16) #x0004))
  (setq *ticks* 1600)
  (check "timer-1us" (= (hw-port-in #x0026 16) 100))
  (hw-set-pad 0 #xAA)
  (check "pad1" (= (hw-port-in #x04D0 8) #xAA))
  (hw-port-out #x0440 8 5)
  (hw-port-out #x0442 16 #x1234)
  (check "crtc-rw" (= (hw-port-in #x0442 16) #x1234))

  ;; 3. Video compositor: GRB555, 256-colour indexed, Layer 1 overlay & 16x16 sprite
  (towns-reset)
  ;; GRB555 red (0x03E0) at (0,0), green (0x7C00) at (1,0), blue (0x001F) at (2,0)
  (phys-write +vram-base+ 2 #x03E0)
  (phys-write (+ +vram-base+ 2) 2 #x7C00)
  (phys-write (+ +vram-base+ 4) 2 #x001F)
  (video-render)
  (check "grb555-red" (= (towns-screen-rgb 0 0) #xFF0000))
  (check "grb555-green" (= (towns-screen-rgb 1 0) #x00FF00))
  (check "grb555-blue" (= (towns-screen-rgb 2 0) #x0000FF))

  ;; 256-colour mode on Layer 0 with custom palette entry 7 = #112233
  (hw-port-out #xFD90 8 7)
  (hw-port-out #xFD94 8 #x11)
  (hw-port-out #xFD96 8 #x22)
  (hw-port-out #xFD92 8 #x33)
  (hw-port-out #xFDA0 8 #x02)                ; Layer 0 = 8bpp 256-colour
  (phys-write +vram-base+ 1 7)
  (video-render)
  (check "pal-8bpp" (= (towns-screen-rgb 0 0) #x112233))

  ;; 4. Sprite 16-colour indexed rendering with H-flip
  (hw-port-out #x0450 8 6)
  (hw-port-out #x0452 8 #x80)                ; enable sprites
  ;; Sprite 0 at (10, 10), pattern 2 (offset 256), indexed colour table 1 (offset 32)
  (phys-write +sram-base+ 2 10)
  (phys-write (+ +sram-base+ 2) 2 10)
  (phys-write (+ +sram-base+ 4) 2 2)
  (phys-write (+ +sram-base+ 6) 2 #x8001)
  ;; Colour table 1, index 3 = pure yellow (G=31, R=31, B=0 -> #x7FE0)
  (phys-write (+ +sram-base+ 32 6) 2 #x7FE0)
  ;; Pattern 2 pixel (0,0) = low nibble 3
  (phys-write (+ +sram-base+ 256) 1 #x03)
  (video-render)
  (check "sprite-4bpp" (= (towns-screen-rgb 10 10) #xFFFF00))

  ;; 5. Phar Lap MP loader test
  (towns-reset)
  (let ((mp (make-array 64 :element-type 'u8 :initial-element 0)))
    (setf (aref mp 0) #x4D (aref mp 1) #x50  ; "MP"
          (aref mp 2) 64 (aref mp 4) 1       ; 64 bytes total
          (aref mp 8) 2                      ; header = 2 paras (32 bytes)
          (aref mp #x14) #x00 (aref mp #x15) #x00 ; EIP offset 0 -> +default-load+
          (aref mp 32) #x90 (aref mp 33) #xCC)
    (check "mp-load" (= (towns-load-bytes mp 64) 0))
    (check "mp-fmt" (= *image-fmt* 1))
    (check "mp-byte" (= (phys-read #x00010000 1) #x90)))

  ;; 6. the PCM through the bus: a square of 32 samples, one a step of the chip's 8 MHz / 384, in the wave window
  (towns-reset)
  (pcm 7 #x80)                               ; on, wave bank 0
  (dotimes (i 16)
    (phys-write (+ +wave-base+ i) 1 #xD0)
    (phys-write (+ +wave-marty-base+ 16 i) 1 #x50))
  (check "wave-rw" (and (= (phys-read +wave-marty-base+ 1) #xD0) (= (phys-read (+ +wave-base+ 31) 1) #x50)))
  (pcm 7 #xC0)                               ; voice 0
  (pcm 0 #xFF) (pcm 1 #xFF) (pcm 2 0) (pcm 3 #x08) (pcm 4 0) (pcm 5 0) (pcm 6 0)
  (pcm 8 #xFE)
  (multiple-value-bind (up loud) (pcm-heard 4800)
    (check "pcm-period" (<= 61 up 63))       ; 8000000 / 384 / 32 = 651 Hz over 4608 frames, the whole blocks
    (check "pcm-heard" (> loud 4000)))
  (pcm 0 0)
  (pcm-heard 480)
  (multiple-value-bind (up loud) (pcm-heard 480)
    (declare (ignore up))
    (check "pcm-volume-0" (= loud 0)))
  (pcm 0 #xFF)
  (pcm 4 32)                                 ; the loop goes to the FFh after the square: the voice stops there
  (pcm-heard 480)
  (multiple-value-bind (up loud) (pcm-heard 480)
    (declare (ignore up))
    (check "pcm-end" (= loud 0)))

  (check "zero-unmapped" (= (+ *unmapped-reads* *unmapped-writes* *port-unmapped*) 0))
  (format t "towns_dev: ~D failures~%" *fails*)
  nil)

(run-tests)
