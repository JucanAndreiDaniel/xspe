;;;; dl.lisp - GX indexed draws from display lists, physical bus address masking, and memory-gap diagnostics (#5146).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies:
;;;;   1. Indexed quad draw (u8 position/texcoord, u16 colour0) from CALL_DL with physical addresses.
;;;;   2. Identical pixels and 0 memory gaps when CALL_DL, CP ARRAY_BASE, LOAD_INDX, and TEX_IMAGE_3 carry
;;;;      cached/uncached virtual upper bits (80xxxxxxh / C0xxxxxxh) and ARRAY_STRIDE carries upper bits.
;;;;   3. Distinct out-of-range diagnostics (address, length, caller: display list, vertex array N,
;;;;      indexed XF array N, palette, texture, copy, FIFO) deduplicated within a single span.
;;;;   4. FL-DL-CALLS and FL-PRIM-DRAWS counters across primitive kinds.

(in-package :isa.gx)

(declaim (type flipper *g*) (type u32 *bad*))
(defvar *g* (make-flipper))
(defparameter *bad* 0)

(defun want (what got value)
  (declare (type string what) (type u64 got value))
  (host-write-string (if (= got value) "ok " "FAIL "))
  (host-write-string what)
  (host-write-string " ")
  (host-write-hex got 1)
  (unless (= got value)
    (setq *bad* (wrap 32 (+ *bad* 1)))
    (host-write-string ", want ")
    (host-write-hex value 1))
  (host-newline)
  nil)

(defun f32w (f) (declare (type single-float f)) (f32-bits f))
(defun push8 (b) (declare (type u32 b)) (gx-fifo-push *g* 1 b) nil)
(defun push16 (h) (declare (type u32 h)) (gx-fifo-push *g* 2 h) nil)
(defun push32 (w) (declare (type u32 w)) (gx-fifo-push *g* 4 w) nil)

(defun bp-load (reg v)
  (declare (type u32 reg v))
  (push8 #x61)
  (push32 (logior (ash reg 24) (logand v #xFFFFFF)))
  nil)

(defun cp-load (reg v)
  (declare (type u32 reg v))
  (push8 #x08) (push8 reg) (push32 v)
  nil)

(defun xf-load1 (addr w0)
  (declare (type u32 addr w0))
  (push8 #x10) (push16 0) (push16 addr) (push32 w0)
  nil)

(defun xf-load-id (addr)
  (declare (type u32 addr))
  (push8 #x10) (push16 11) (push16 addr)
  (push32 (f32w 1.0)) (push32 0) (push32 0) (push32 0)
  (push32 0) (push32 (f32w 1.0)) (push32 0) (push32 0)
  (push32 0) (push32 0) (push32 (f32w 1.0)) (push32 0)
  nil)

(defun mem-f32 (addr f)
  (declare (type u32 addr) (type single-float f))
  (mem-write 32 addr (f32w f))
  nil)

(defun setup-scene ()
  (gx-reset *g*)
  ;; 8 x 8 I8 texture at #x10000: texel (3, 5) = #x63
  (dotimes (y 8)
    (dotimes (x 8)
      (mem-write 8 (+ #x10000 (* 32 (ash y -2)) (* 8 (logand y 3)) (logand x 7))
                 (+ #x10 (* #x10 y) x))))
  ;; vertex position array (array 0) at #x12000: 4 XYZ f32 vertices forming quad (10,10)-(26,26)
  (mem-f32 #x12000 10.0) (mem-f32 #x12004 10.0) (mem-f32 #x12008 -2.0)
  (mem-f32 #x1200C 26.0) (mem-f32 #x12010 10.0) (mem-f32 #x12014 -2.0)
  (mem-f32 #x12018 26.0) (mem-f32 #x1201C 26.0) (mem-f32 #x12020 -2.0)
  (mem-f32 #x12024 10.0) (mem-f32 #x12028 26.0) (mem-f32 #x1202C -2.0)
  ;; vertex colour 0 array (array 2) at #x12100: RGBA8 white at index 1
  (mem-write 32 #x12100 #x000000FF)
  (mem-write 32 #x12104 #xFFFFFFFF)
  ;; vertex texcoord 0 array (array 4) at #x12200: (0.4375, 0.6875) -> texel (3, 5) = #x63
  (mem-f32 #x12200 0.4375) (mem-f32 #x12204 0.6875)
  ;; indexed XF array 12 at #x12300: 1 word at element 2 (stride 4) = #x12345678
  (mem-write 32 #x12308 #x12345678)
  ;; display list at #x13000 (32 bytes): DRAW quads VAT0, 4 indexed vertices, padded with NOPs
  (dotimes (i 32) (mem-write 8 (+ #x13000 i) 0))
  (mem-write 8 #x13000 #x80) (mem-write 16 #x13001 4)
  (dotimes (k 4)
    (let ((o (+ #x13003 (* 4 k))))
      (declare (type u32 o))
      (mem-write 8 o k)
      (mem-write 16 (+ o 1) 1)
      (mem-write 8 (+ o 3) 0)))
  ;; VCD: pos u8-indexed (2), color0 u16-indexed (3), tex0 u8-indexed (2)
  (cp-load #x50 (logior (ash 2 9) (ash 3 13)))
  (cp-load #x60 2)
  ;; VAT0: pos XYZ f32, color0 RGBA8, tex0 ST f32
  (cp-load #x70 (logior 1 (ash 4 1) (ash 1 13) (ash 5 14) (ash 1 21) (ash 4 22)))
  (cp-load #x80 0) (cp-load #x90 0)
  ;; matrices, ortho projection, viewport
  (xf-load-id 0) (xf-load-id #xF0) (xf-load1 #x1018 (ash 60 6))
  (push8 #x10) (push16 6) (push16 #x1020)
  (push32 (f32w (/ 2.0 640.0))) (push32 (f32w -1.0))
  (push32 (f32w (/ -1.0 240.0))) (push32 (f32w 1.0))
  (push32 (f32w -0.1)) (push32 (f32w -1.0)) (push32 1)
  (push8 #x10) (push16 5) (push16 #x101A)
  (push32 (f32w 320.0)) (push32 (f32w -240.0)) (push32 (f32w 16777215.0))
  (push32 (f32w 662.0)) (push32 (f32w 582.0)) (push32 (f32w 16777215.0))
  (xf-load1 #x1009 1) (xf-load1 #x100E 1) (xf-load1 #x1010 1)
  (xf-load1 #x103F 1) (xf-load1 #x1040 (ash 5 7))
  ;; BP: 1 texcoord, 1 channel, 1 TEV stage outputting texture map 0
  (bp-load #x00 (logior 1 (ash 1 4)))
  (bp-load #x20 (logior 342 (ash 342 12)))
  (bp-load #x21 (logior (+ 479 342) (ash (+ 639 342) 12)))
  (bp-load #x59 (logior 171 (ash 171 10)))
  (bp-load #xF6 4) (bp-load #xF7 (logior 2 (ash 3 2)))
  (bp-load #xF3 (logior (ash 7 16) (ash 7 19)))
  (bp-load #x41 8) (bp-load #x43 (ash 1 6))
  (bp-load #x80 0)
  (bp-load #x88 (logior 7 (ash 7 10) (ash 1 20)))
  (bp-load #x94 (ash #x10000 -5))
  (bp-load #x30 7) (bp-load #x31 7)
  (bp-load #x28 (logior 0 (ash 0 3) (ash 1 6)))
  (bp-load #xC0 (logior 8 (ash 15 4) (ash 15 8) (ash 15 12) (ash 1 19)))
  (bp-load #xC1 (logior (ash 5 4) (ash 7 7) (ash 7 10) (ash 7 13) (ash 1 19)))
  nil)

(define-entry main "main" ()
  (setup-scene)
  ;; 1. Physical addresses
  (cp-load #xA0 #x12000) (cp-load #xB0 12)
  (cp-load #xA2 #x12100) (cp-load #xB2 4)
  (cp-load #xA4 #x12200) (cp-load #xB4 8)
  (push8 #x40) (push32 #x13000) (push32 32)
  (want "phys DL indexed pixel" (gx-peek-color *g* 18 18 1) #xFF636363)
  (want "phys DL gaps" (gx-gap-count *g* +gap-memory+) 0)

  ;; 2. SDK virtual addresses (80xxxxxxh / C0xxxxxxh) + upper bits in ARRAY_STRIDE + bit 21 in TEX_IMAGE_3
  (gx-poke-color *g* 18 18 #xFF000000)
  (cp-load #xA0 #x80012000) (cp-load #xB0 #xAA00000C)
  (cp-load #xA2 #xC0012100) (cp-load #xB2 #xBB000004)
  (cp-load #xA4 #x80012200) (cp-load #xB4 #xCC000008)
  (bp-load #x94 (logior (ash 1 21) (ash #x10000 -5)))
  (push8 #x40) (push32 #x80013000) (push32 32)
  (want "cached virtual DL pixel" (gx-peek-color *g* 18 18 1) #xFF636363)
  (want "cached virtual gaps" (gx-gap-count *g* +gap-memory+) 0)

  ;; 3. Uncached virtual DL + LOAD_INDX_A with cached virtual base
  (gx-poke-color *g* 18 18 #xFF000000)
  (cp-load #xAC #x80012300) (cp-load #xBC 4)
  (push8 #x20) (push16 2) (push16 #x0020)
  (push8 #x40) (push32 #xC0013000) (push32 32)
  (want "uncached virtual DL pixel" (gx-peek-color *g* 18 18 1) #xFF636363)
  (want "LOAD_INDX_A virtual word" (aref (fl-xf *g*) #x20) #x12345678)
  (want "uncached virtual gaps" (gx-gap-count *g* +gap-memory+) 0)
  (want "display lists counted" (fl-dl-calls *g*) 3)
  (want "quad draws counted" (aref (fl-prim-draws *g*) 0) 3)

  ;; 4. Out-of-range diagnostics: distinct address/length/caller for each source
  (push8 #x40) (push32 #x01801000) (push32 32)                     ; display list
  (cp-load #xA0 #x01802000) (cp-load #xB0 12)
  (push8 #x90) (push16 3)                                           ; triangles (prim 2)
  (dotimes (k 3) (push8 0) (push16 1) (push8 0))                    ; vertex array 0
  (cp-load #xAC #x01803000) (cp-load #xBC 4)
  (push8 #x20) (push16 0) (push16 #x0021)                           ; indexed XF array 12
  (bp-load #x64 (ash #x01804000 -5))
  (bp-load #x65 (ash 1 10))                                         ; palette (1 line = 32 B)
  (gx-texture-hash *g* #x01805000 64 0 1)                           ; texture
  (bp-load #x49 0) (bp-load #x4A (logior 3 (ash 3 10)))
  (bp-load #x4B (ash #x01806000 -5)) (bp-load #x4D 1) (bp-load #x4E 256)
  (bp-load #x52 (ash 1 14))                                         ; copy (4x4 XFB)
  (gx-mem-bad *g* #x01807000 32 +gx-who-fifo+ 0 0)                  ; FIFO
  (want "triangle draws counted" (aref (fl-prim-draws *g*) 2) 1)
  (want "total draws counted" (fl-draws *g*) 4)
  (want "total display lists" (fl-dl-calls *g*) 4)
  (if (= *bad* 0) (host-write-string "all as wanted") (progn (host-write-udec *bad*) (host-write-string " wrong")))
  (host-newline)
  nil)
