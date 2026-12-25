;;;; pixel.lisp - a pixel of the Quadra 800 DAFB framebuffer as an instruction.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each scanline carries its VRAM byte offset (ROW) and executes one instruction
;;;; selecting the display depth: blank, 1bpp MSB-first monochrome, 8bpp RAMDAC
;;;; CLUT, 16bpp big-endian RGB555, or 32bpp big-endian 00RRGGBB. From the same
;;;; instruction bodies come the processor executor (SCREEN-STEP) and the GPU
;;;; compute graph (DEFINE-PIXEL-NODES).

(in-package :isa.dafbvid)

(defconstant +screen-width+ 640)
(defconstant +screen-height+ 480)
(defconstant +screen-steps+ 1 "the instructions of a pixel's program")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +mode-blank+ 0 "display disabled")
  (defconstant +mode-1bpp+  1 "1bpp monochrome, MSB first (0 = white, 1 = black)")
  (defconstant +mode-8bpp+  2 "8bpp indexed colour via 256-entry CLUT")
  (defconstant +mode-16bpp+ 3 "16bpp big-endian RGB555")
  (defconstant +mode-32bpp+ 4 "32bpp big-endian 00RRGGBB"))

(defstruct (screen (:conc-name screen-))
  (vram (make-array 262144 :element-type '(unsigned-byte 32) :initial-element 0)
        :type (simple-array (unsigned-byte 32) (262144)))
  (clut (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0)
        :type (simple-array (unsigned-byte 32) (256)))
  (row 0 :type u32) (x 0 :type u32) (y 0 :type u32) (rgb 0 :type u32))

(defregs screen
  (vram :count 262144 :width 32 :doc "1 MiB VRAM as big-endian 32-bit words")
  (clut :count 256 :width 24 :storage 32 :doc "256-entry RAMDAC CLUT, #x00RRGGBB")
  (row :width 21 :storage 32 :doc "scanline start byte offset in VRAM (clamped at 1 MiB)")
  (x :width 10 :storage 32)
  (y :width 9 :storage 32 :doc "scanline number; no instruction reads it")
  (rgb :width 24 :storage 32))

(defisa screen :width 8 :word 8 :endian :big :state screen
  :doc "a pixel of the DAFB 640x480 framebuffer: mode opcode")

(defmacro vram-word (n)
  "big-endian 32-bit VRAM word N, or 0 past the 1 MiB end"
  `(let ((i ,n)) (if (< i 262144) (reg vram i) 0)))

(defmacro vram-byte (off)
  "VRAM byte at byte offset OFF, or 0 past the 1 MiB end"
  `(let ((a ,off))
     (logand (ash (vram-word (ash a -2)) (- (* 8 (- 3 (logand a 3))))) #xFF)))

(definsn screen blank "0000 0000" (:doc "display off: black")
  (set-reg rgb 0))

(definsn screen mono1 "0000 0001" (:doc "1bpp monochrome, MSB first: 0 = white, 1 = black")
  (let* ((b (vram-byte (+ (reg row) (ash (reg x) -3))))
         (bit (logand (ash b (- (- 7 (logand (reg x) 7)))) 1)))
    (set-reg rgb (if (= bit 1) #x000000 #xFFFFFF))))

(definsn screen clut8 "0000 0010" (:doc "8bpp indexed colour through the 256-entry 24-bit CLUT")
  (set-reg rgb (reg clut (vram-byte (+ (reg row) (reg x))))))

(definsn screen rgb555 "0000 0011" (:doc "16bpp big-endian RGB555 widened to 24-bit RGB")
  (let* ((a (+ (reg row) (ash (reg x) 1)))
         (p (if (< (+ a 1) 1048576)
                (logior (ash (vram-byte a) 8) (vram-byte (+ a 1)))
                0))
         (r5 (logand (ash p -10) 31))
         (g5 (logand (ash p -5) 31))
         (b5 (logand p 31))
         (r (logior (ash r5 3) (ash r5 -2)))
         (g (logior (ash g5 3) (ash g5 -2)))
         (b (logior (ash b5 3) (ash b5 -2))))
    (set-reg rgb (logior (ash r 16) (ash g 8) b))))

(definsn screen rgb32 "0000 0100" (:doc "32bpp big-endian 00RRGGBB")
  (let ((a (+ (reg row) (ash (reg x) 2))))
    (set-reg rgb (if (< (+ a 3) 1048576)
                     (logior (ash (vram-byte (+ a 1)) 16)
                             (ash (vram-byte (+ a 2)) 8)
                             (vram-byte (+ a 3)))
                     0))))

(defun screen-illegal (cpu insn)
  (declare (type screen cpu) (type (unsigned-byte 8) insn) (ignore cpu))
  (host-write-string "dafbvid: no instruction of a pixel has the word ")
  (host-write-hex insn 2) (host-newline)
  nil)

(define-executor screen-step screen :illegal screen-illegal)
