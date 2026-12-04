;;;; dma.lisp - the copy engine (MAXWELL_DMA_COPY_A, 0xB0B5): copies between pitch linear operands, the remap, the release.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/gpu/maxwell/dma.c (dma_method,
;;;; dma_launch, dma_decode_launch, dma_remap, dma_kind_sides,
;;;; dma_release_semaphore), maxwell_dma_regs.h, gpu.h (gpu_dma_pitch) and
;;;; tests/support/dma_ref.c (the copy on the CPU: ref_read, ref_remap,
;;;; ref_write) ([SCARLETNX]), which are ported from Eden
;;;; (src/video_core/engines/maxwell_dma.cpp and maxwell_dma.h):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2025 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; The registers (method indices, open-gpu-doc's clb0b5.h divided by 4):
;;;;
;;;;   0x90, 0x91  the completion semaphore's address (bits 39:32, 31:0)
;;;;   0x92        its payload
;;;;   0xC0        LAUNCH_DMA (below)
;;;;   0x100-0x103 the source's and the destination's address
;;;;   0x104-0x105 their pitches (signed: a line may lie below the one before)
;;;;   0x106       the elements of a line, 0x107 the lines
;;;;   0x1C0-0x1C2 the remap: constants A and B, the components word
;;;;   0x1C3, 0x1CA a block linear destination's and source's parameters
;;;;
;;;; LAUNCH_DMA: bits 4:3 the semaphore (1 one word, the payload; 2 four
;;;; words, the payload, 0 and the 64-bit timestamp), bit 7 the source's
;;;; layout and bit 8 the destination's (1 pitch linear, 0 block linear),
;;;; bit 9 multi-line (else one line, its layouts read from the PTE kinds),
;;;; bit 10 the remap.
;;;;
;;;; An element is one byte, or with the remap the bytes of its components:
;;;; each has 1 to 4 bytes (bits 17:16 plus 1), the source has 1 to 4
;;;; (bits 21:20 plus 1) and the destination 1 to 4 (bits 25:24 plus 1).
;;;; Destination component k (its selector in bits 4k+2:4k) takes source
;;;; component 0 to 3 (0 when the source has no such component), the low
;;;; bytes of constant A (4) or B (5), or keeps its bytes (6 and 7). A
;;;; launch whose components all take a constant reads no source.
;;;;
;;;; ScarletNX copies on the GPU; its reference on the CPU reads the whole
;;;; source into a buffer (256 MiB at most), remaps it, then writes the
;;;; destination. Here the copy goes element by element, with no buffer, so
;;;; no size to fix at build time: forward, or backward from the last
;;;; element when the destination starts above the source, so that an
;;;; overlap of one line, or of lines with equal pitches and elements,
;;;; gives what the buffer gives. Other overlaps (lines of different
;;;; pitches, a remap that changes the element's size) can differ from
;;;; the buffer. A copy of more than 256 MiB is refused (ScarletNX's
;;;; DMA_MAX_BYTES: a bad register value), counted and said once.
;;;;
;;;; Not done yet: a block linear operand (multi-line with bit 7 or 8
;;;; clear, or one line whose two sides' PTE kinds differ, which ScarletNX
;;;; walks as GOB rows); counted (*MX-UNRUN*) and named once, nothing is
;;;; copied. One line between kinds that is not in whole 64-byte GOB rows
;;;; from a row's start goes as it lies, as in ScarletNX.

(in-package :isa.maxwell)

(defconstant +dma-max-bytes+ (ash 256 20))   ; ScarletNX's DMA_MAX_BYTES

(declaim (type (unsigned-byte 64) *mx-dma-copies*))
(defparameter *mx-dma-copies* 0)        ; launches that copied

(defmacro dma-addr (ch hi lo) `(logior (ash (logand (reg-dma ,ch ,hi) #xFF) 32) (reg-dma ,ch ,lo)))

(defun mx-dma-element (ch src dst remap cs ns nd comps)
  "one element from SRC to DST: its byte, or with REMAP its components"
  (declare (type (unsigned-byte 32) ch remap cs ns nd comps) (type (unsigned-byte 64) src dst))
  (if (= remap 0)
      (mx-write8 dst (mx-read8 src))
      (dotimes (k nd)
        (let ((sel (logand (ash comps (- (* 4 k))) 7)) (to (+ dst (* k cs))))
          (declare (type (unsigned-byte 32) sel) (type (unsigned-byte 64) to))
          (cond ((or (= sel (mxv :dma set-remap-components dst-x const-a))
                     (= sel (mxv :dma set-remap-components dst-x const-b)))
                 (let ((c (if (= sel (mxv :dma set-remap-components dst-x const-a))
                              (reg-dma ch set-remap-const-a)
                              (reg-dma ch set-remap-const-b))))
                   (declare (type (unsigned-byte 32) c))
                   (dotimes (j cs) (mx-write8 (+ to j) (ldb (byte 8 (* 8 j)) c)))))
                ((< sel (mxv :dma set-remap-components dst-x const-a))          ; src-x to src-w
                 (dotimes (j cs) (mx-write8 (+ to j) (if (< sel ns) (mx-read8 (+ src (* sel cs) j)) 0))))))))
  nil)

(defun mx-dma-copy (ch src dst pitch-in pitch-out width lines remap cs ns nd comps)
  "LINES lines of WIDTH elements, line k at SRC + k x PITCH-IN and DST + k x PITCH-OUT (signed pitches), backward
   when the destination starts above the source"
  (declare (type (unsigned-byte 32) ch pitch-in pitch-out width lines remap cs ns nd comps)
           (type (unsigned-byte 64) src dst))
  (let ((ein (if (= remap 1) (* cs ns) 1)) (eout (if (= remap 1) (* cs nd) 1))
        (n (* width lines)) (back (> dst src)))
    (declare (type (unsigned-byte 32) ein eout n))
    (dotimes (s n)
      (let* ((k (if back (- n 1 s) s)) (y (floor k width)) (x (- k (* y width)))
             (from (wrap 64 (+ src (* (sext 32 pitch-in) y) (* x ein))))
             (to (wrap 64 (+ dst (* (sext 32 pitch-out) y) (* x eout)))))
        (declare (type (unsigned-byte 32) k y x) (type (unsigned-byte 64) from to))
        (mx-dma-element ch from to remap cs ns nd comps))))
  nil)

(defun mx-dma-release (ch type)
  "the completion semaphore (Eden's ReleaseSemaphore): one word, or the payload, 0 and the timestamp"
  (declare (type (unsigned-byte 32) ch type))
  (let ((a (dma-addr ch set-semaphore-a set-semaphore-b)))
    (declare (type (unsigned-byte 64) a))
    (when (or (= type (mxv :dma launch-dma semaphore-type release-one-word-semaphore))
              (= type (mxv :dma launch-dma semaphore-type release-four-word-semaphore)))
      (mx-write32 a (reg-dma ch set-semaphore-payload))
      (when (= type (mxv :dma launch-dma semaphore-type release-four-word-semaphore))
        (mx-write32 (+ a 4) 0)
        (mx-write32 (+ a 8) (ldb (byte 32 0) *maxwell-ticks*))
        (mx-write32 (+ a 12) (ldb (byte 32 32) *maxwell-ticks*)))))
  nil)

(defmethod-mx :dma launch-dma (ch v i last)
  (let* ((multi (mxf :dma launch-dma multi-line-enable v)) (remap (mxf :dma launch-dma remap-enable v))
         (width (reg-dma ch line-length-in)) (lines (if (= multi 1) (reg-dma ch line-count) 1))
         (comps (reg-dma ch set-remap-components))
         (cs (+ (mxf :dma set-remap-components component-size comps) 1))
         (ns (+ (mxf :dma set-remap-components num-src-components comps) 1))
         (nd (+ (mxf :dma set-remap-components num-dst-components comps) 1))
         (ein (if (= remap 1) (* cs ns) 1)) (eout (if (= remap 1) (* cs nd) 1))
         (src (dma-addr ch offset-in-upper offset-in-lower)) (dst (dma-addr ch offset-out-upper offset-out-lower))
         (fill 1))
    (declare (type (unsigned-byte 32) multi remap width lines comps cs ns nd ein eout) (type (unsigned-byte 64) src dst)
             (type (unsigned-byte 8) fill))
    (if (= remap 1)
        (dotimes (k nd)
          (let ((sel (logand (ash comps (- (* 4 k))) 7)))
            (declare (type (unsigned-byte 32) sel))
            (unless (or (= sel (mxv :dma set-remap-components dst-x const-a))
                        (= sel (mxv :dma set-remap-components dst-x const-b)))
              (setq fill 0))))
        (setq fill 0))
    (when (and (> width 0) (> lines 0))
      (let ((wl (* width lines))
            (kinds-differ (/= (if (= (gmmu-kind src) +gmmu-kind-pitch+) 1 0) (if (= (gmmu-kind dst) +gmmu-kind-pitch+) 1 0))))
        (declare (type (unsigned-byte 64) wl))
        (cond ((or (> wl +dma-max-bytes+) (and (= fill 0) (> (* wl ein) +dma-max-bytes+)) (> (* wl eout) +dma-max-bytes+))
               (mx-refuse-once 1))
              ((and (= multi 1) (or (mx-is :dma launch-dma src-memory-layout blocklinear v)
                                    (mx-is :dma launch-dma dst-memory-layout blocklinear v)))
               (mx-unrun 4 (mxr :dma launch-dma) 1))
              ((and (= multi 0) kinds-differ (= remap 0) (= (logand width 63) 0)
                    (= (logand (if (= (gmmu-kind src) +gmmu-kind-pitch+) dst src) 63) 0))
               (mx-unrun 4 (mxr :dma launch-dma) 1))
              (t (when (and (= multi 0) kinds-differ (mx-say-once 11))
                   (say 0 "maxwell: a DMA copy of one line between a pitch and a block linear PTE kind is not in"
                        " whole 64-byte GOB rows from a row's start: its bytes go as they lie"))
                 (setq *mx-dma-copies* (+ *mx-dma-copies* 1))
                 (mx-dma-copy ch src dst (reg-dma ch pitch-in) (reg-dma ch pitch-out) width lines
                              remap cs ns nd comps)))))
    (mx-dma-release ch (mxf :dma launch-dma semaphore-type v))))
