;;;; pixel.lisp - a pixel of the 3DO VDL RGB555 scanout as an instruction.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each scanline carries its framebuffer byte offset (SRC, into 2 MiB DRAM
;;;; followed by 1 MiB VRAM), background colour (BG), and LRFORM row parity
;;;; (BOTTOM), executing one instruction: solid background fill, linear 16-bit
;;;; big-endian RGB555, or two-row interleaved LRFORM, each mapped through the
;;;; 32-entry per-channel CLUT. From the same instruction bodies come the
;;;; processor executor (SCREEN-STEP) and the GPU compute graph
;;;; (DEFINE-PIXEL-NODES).

(in-package :isa.vdlvid)

(defconstant +screen-width+ 320)
(defconstant +screen-height+ 240)
(defconstant +screen-steps+ 1 "the instructions of a pixel's program")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +mode-fill+   0 "solid background colour")
  (defconstant +mode-linear+ 1 "linear 16-bit big-endian RGB555 through the CLUT")
  (defconstant +mode-lrform+ 2 "two-row interleaved LRFORM RGB555 through the CLUT"))

(defstruct (screen (:conc-name screen-))
  (mem (make-array 786432 :element-type '(unsigned-byte 32) :initial-element 0)
       :type (simple-array (unsigned-byte 32) (786432)))
  (clut (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
        :type (simple-array (unsigned-byte 32) (32)))
  (src 0 :type u32) (bg 0 :type u32) (bottom 0 :type u32)
  (x 0 :type u32) (y 0 :type u32) (rgb 0 :type u32))

(defregs screen
  (mem :count 786432 :width 32 :doc "2 MiB DRAM ($000000-$1FFFFF) followed by 1 MiB VRAM ($200000-$2FFFFF), big-endian words")
  (clut :count 32 :width 24 :storage 32 :doc "32-entry RGB CLUT: R in bits 23..16, G in 15..8, B in 7..0")
  (src :width 22 :storage 32 :doc "scanline start byte address in DRAM/VRAM (clamped at 3 MiB)")
  (bg :width 24 :storage 32 :doc "background colour for fill scanlines, #x00RRGGBB")
  (bottom :width 1 :storage 32 :doc "LRFORM halfword select: 0 = upper (even row), 1 = lower (odd row)")
  (x :width 9 :storage 32)
  (y :width 8 :storage 32 :doc "scanline number; no instruction reads it")
  (rgb :width 24 :storage 32))

(defisa screen :width 8 :word 8 :endian :big :state screen
  :doc "a pixel of the 3DO VDL 320x240 scanout: mode opcode")

(defmacro mem-word (n)
  "big-endian 32-bit DRAM/VRAM word N, or 0 past the 3 MiB end"
  `(let ((i ,n)) (if (< i 786432) (reg mem i) 0)))

(defmacro clut-rgb (p)
  "16-bit RGB555 value P through the 32-entry 24-bit CLUT"
  `(let* ((px ,p)
          (r (logand (ash (reg clut (logand (ash px -10) 31)) -16) #xFF))
          (g (logand (ash (reg clut (logand (ash px -5) 31)) -8) #xFF))
          (b (logand (reg clut (logand px 31)) #xFF)))
     (logior (ash r 16) (ash g 8) b)))

(definsn screen fill "0000 0000" (:doc "solid background colour")
  (set-reg rgb (reg bg)))

(definsn screen linear "0000 0001" (:doc "linear 16-bit big-endian RGB555 through the CLUT")
  (let* ((a (+ (reg src) (ash (reg x) 1)))
         (w (mem-word (ash a -2)))
         (p (if (= (logand a 2) 0) (logand (ash w -16) #xFFFF) (logand w #xFFFF))))
    (set-reg rgb (clut-rgb p))))

(definsn screen lrform "0000 0010" (:doc "two-row interleaved LRFORM 16-bit big-endian RGB555 through the CLUT")
  (let* ((a (+ (reg src) (ash (reg x) 2)))
         (w (mem-word (ash a -2)))
         (p (if (= (reg bottom) 0) (logand (ash w -16) #xFFFF) (logand w #xFFFF))))
    (set-reg rgb (clut-rgb p))))

(defun screen-illegal (cpu insn)
  (declare (type screen cpu) (type (unsigned-byte 8) insn) (ignore cpu))
  (host-write-string "vdlvid: no instruction of a pixel has the word ")
  (host-write-hex insn 2) (host-newline)
  nil)

(define-executor screen-step screen :illegal screen-illegal)
