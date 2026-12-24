;;;; lcd.lisp - the display's timing: lines, the blanks, DISPSTAT, VCOUNT and their interrupts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A line is 1232 cycles, its horizontal blank from cycle 1007; a frame is
;;;; 228 lines, 160 of them shown (params.lisp). As [NBA] Sources/HW/PPU/
;;;; PPU.cc has it: at a line's horizontal blank DISPSTAT's bit 1 is set and
;;;; its interrupt raised (DISPSTAT bit 4), on every line; a shown line is
;;;; made then (GPU-LINE, gpu.lisp) and the DMA channels that wait for the
;;;; horizontal blank run (on a shown line); at line 227's the next frame
;;;; begins for the display (GPU-FRAME-START). At the next line's start VCOUNT counts on and
;;;; DISPSTAT's bit 2 says whether it matches DISPSTAT's bits 8-15, its
;;;; interrupt (bit 5) raised when the match begins, as it is again at each
;;;; write of DISPSTAT ([NBA] Registers.cc). At line 160 the vertical blank
;;;; begins: its DMA, DISPSTAT's bit 0, its interrupt (bit 3), the frame whole
;;;; (GPU-VBLANK), the save memory to its file when it changed (save.lisp); bit 0 goes at line 227. DMA3's video capture runs at the
;;;; start of lines 2-161 and stops at 162. Not described: the cycle each
;;;; interrupt takes to follow its flag ([NBA]), the frame's lines made in
;;;; step with the dots.

(in-package :sys.gba)

(declaim (type u16 *dispstat* *vcount*) (type u8 *in-hblank*) (type u64 *line-start*))
(defparameter *dispstat* 0)              ; bits 0-2 the flags, 3-5 the interrupts asked for, 8-15 VCOUNT's match
(defparameter *vcount* 0)
(defparameter *in-hblank* 0)
(defparameter *line-start* 0)            ; the cycle the line began at

(defun vcount-match ()
  "DISPSTAT's VCOUNT match flag again, its interrupt raised when the match begins"
  (let ((m (if (= *vcount* (ash *dispstat* -8)) 1 0)))
    (declare (type u16 m))
    (when (and (= m 1) (= (bit-at *dispstat* 2) 0) (= (bit-at *dispstat* 5) 1)) (board-irq-raise +irq-vcount+))
    (setq *dispstat* (logior (logand *dispstat* (lognot 4)) (ash m 2))))
  nil)

(defun lcd-reset (line dot)
  "the display at line LINE, DOT cycles into it (the place the BIOS's boot leaves it; *CYCLES* is DOT or more)"
  (declare (type u16 line) (type u32 dot))
  (setq *vcount* line *line-start* (- *cycles* dot) *in-hblank* (if (>= dot +hblank-cycle+) 1 0)
        *dispstat* (logior (if (and (>= line +screen-lines+) (< line (- +frame-lines+ 1))) 1 0)
                           (if (>= dot +hblank-cycle+) 2 0)))
  (vcount-match)
  (board-schedule +ev-lcd+ (+ *line-start* (if (= *in-hblank* 1) +line-cycles+ +hblank-cycle+)))
  nil)

(defun line-begins ()
  "a line begins: VCOUNT's match, the video capture's DMA, the vertical blank's start (its DMA) or end"
  (vcount-match)
  (cond ((and (>= *vcount* 2) (< *vcount* (+ +screen-lines+ 2))) (dma-trigger +dma-special+))
        ((= *vcount* (+ +screen-lines+ 2)) (dma-video-stop)))
  (cond ((= *vcount* +screen-lines+)
         (dma-trigger +dma-vblank+)
         (setq *dispstat* (logior *dispstat* 1))
         (when (= (bit-at *dispstat* 3) 1) (board-irq-raise +irq-vblank+))
         (gpu-vblank)
         (saves-flush)
         (setq *frames* (+ *frames* 1) *frame-done* 1))
        ((= *vcount* (- +frame-lines+ 1))
         (setq *dispstat* (logand *dispstat* (lognot 1)))))
  nil)

(defun lcd-event ()
  "the line's horizontal blank, or its end"
  (if (= *in-hblank* 0)
      (progn
        (setq *in-hblank* 1 *dispstat* (logior *dispstat* 2))
        (when (< *vcount* +screen-lines+)
          (gpu-line *vcount*)
          (dma-trigger +dma-hblank+))
        (when (= *vcount* (- +frame-lines+ 1)) (gpu-frame-start))
        (when (= (bit-at *dispstat* 4) 1) (board-irq-raise +irq-hblank+))
        (board-schedule +ev-lcd+ (+ *line-start* +line-cycles+)))
      (progn
        (setq *in-hblank* 0 *dispstat* (logand *dispstat* (lognot 2))
              *line-start* (+ *line-start* +line-cycles+)
              *vcount* (if (>= (+ *vcount* 1) +frame-lines+) 0 (+ *vcount* 1)))
        (board-schedule +ev-lcd+ (+ *line-start* +hblank-cycle+))
        (line-begins)))
  nil)
