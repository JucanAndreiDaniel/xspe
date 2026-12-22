;;;; dma.lisp - the ARM9's four DMA channels: 040000B0h-040000EFh.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; DMAxSAD, DMAxDAD and DMAxCNT (bits 0-20 the count, 0 meaning 200000h;
;;;; 21-22 the destination's step: up, down, held, up and reloaded; 23-24 the
;;;; source's: up, down, held; 25 repeat; 26 words, else halfwords; 27-29 the
;;;; start mode; 30 an interrupt at the end; 31 on), and the four fill words
;;;; at 040000E0h (GBATEK "DS DMA Transfers" *(unverified)*). The start modes:
;;;; 0 at once, 1 the vertical blank, 2 the horizontal blank (visible lines),
;;;; 3 the display's line start, 4 the main memory display, 5 the card's
;;;; data, 6 the GBA slot, 7 the geometry FIFO.
;;;;
;;;; As [SCARLETNX-NDS] src/nds/board/dma.c: a transfer runs whole when it
;;;; starts (the board keeps no bus time); a card channel takes the card's
;;;; words as long as the card has them, its count again each time it repeats;
;;;; the main memory display's channel sends a line (128 words) at each
;;;; visible line. A geometry FIFO channel sends its words while the GPU
;;;; says the FIFO wants them (NDS-GX-FIFO-WANTS-DMA), 112 words at a time
;;;; (GBATEK *(unverified)*), and again at each line while it has words left.
;;;; A channel is on the bus: it does not see the TCMs (bus.lisp DMA-READ).

(in-package :sys.nds)

;; the bytes of the card's block not read yet (card.lisp's slot sets it; a card channel takes them)
(declaim (type u32 *card-left*))
(defparameter *card-left* 0)

(defconstant +dma-now+ 0)
(defconstant +dma-vblank+ 1)
(defconstant +dma-hblank+ 2)
(defconstant +dma-line+ 3)
(defconstant +dma-display+ 4)
(defconstant +dma-card+ 5)
(defconstant +dma-gba+ 6)
(defconstant +dma-gxfifo+ 7)

(declaim (type (simple-array u32 (4)) *dma-src* *dma-dst* *dma-cnt* *dma-at-src* *dma-at-dst* *dma-left* *dma-fill*)
         (type (simple-array u8 (4)) *dma-running*) (type u64 *dma-units*))
(defparameter *dma-src* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-dst* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-cnt* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-at-src* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-at-dst* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-left* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-fill* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma-running* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *dma-units* 0)             ; halfwords and words moved, for the summary

(defmacro dma-mode (c) `(ldb (byte 3 27) ,c))
(defmacro dma-count (c) `(let ((n (ldb (byte 21 0) ,c))) (if (= n 0) #x200000 n)))

(defun dma-run (ch count)
  "COUNT units of channel CH now; then its end: the count again (repeat), or off; its interrupt"
  (declare (type u8 ch) (type u32 count))
  (let* ((c (aref *dma-cnt* ch)) (width (if (logbitp 26 c) 32 16)) (bytes (if (logbitp 26 c) 4 2))
         (to (ldb (byte 2 21) c)) (from (ldb (byte 2 23) c))
         (s (logand (aref *dma-at-src* ch) (lognot (- bytes 1))))
         (d (logand (aref *dma-at-dst* ch) (lognot (- bytes 1)))))
    (declare (type u32 s d bytes) (type u8 width to from))
    (dotimes (i count)
      (dma-write width d (dma-read width s))
      (setq s (wrap 32 (case from (0 (+ s bytes)) (1 (- s bytes)) (t s)))
            d (wrap 32 (case to ((0 3) (+ d bytes)) (1 (- d bytes)) (t d)))))
    (setq *dma-units* (+ *dma-units* count))
    (setf (aref *dma-at-src* ch) s (aref *dma-at-dst* ch) d)
    (if (< count (aref *dma-left* ch))
        (setf (aref *dma-left* ch) (- (aref *dma-left* ch) count))
        (let ((mode (dma-mode c)))
          (if (and (logbitp 25 c) (/= mode +dma-now+) (/= mode +dma-gxfifo+))
              (progn
                (setf (aref *dma-left* ch) (dma-count c))
                (when (= to 3) (setf (aref *dma-at-dst* ch) (aref *dma-dst* ch))))
              (setf (aref *dma-cnt* ch) (logand c #x7FFFFFFF) (aref *dma-running* ch) 0))
          (when (logbitp 30 c) (board-irq-raise (+ +irq-dma0+ ch))))))
  nil)

(defun dma-card-feed (ch)
  "the card's words to channel CH as long as the card has them, while the slot is the ARM9's: else a read takes none"
  (declare (type u8 ch))
  (loop while (and (= (aref *dma-running* ch) 1) (= (card-cpu) 0) (>= *card-left* 4))
        do (let ((words (ash *card-left* -2)) (was *card-left*))
             (declare (type u32 words was))
             (dma-run ch (min words (aref *dma-left* ch)))
             ;; a round that took nothing from the card (its source is elsewhere) is the last
             (when (= *card-left* was) (return))))
  nil)

(defun dma-gx-feed (ch)
  "channel CH's words to the geometry FIFO while the GPU wants them, 112 at a time"
  (declare (type u8 ch))
  (loop while (and (= (aref *dma-running* ch) 1) (= (nds-gx-fifo-wants-dma) 1))
        do (dma-run ch (min 112 (aref *dma-left* ch))))
  nil)

(defun dma-control-write (ch v)
  "DMAxCNT of channel CH written whole: a channel turned on starts"
  (declare (type u8 ch) (type u32 v))
  (let ((old (aref *dma-cnt* ch)))
    (setf (aref *dma-cnt* ch) v)
    (if (not (logbitp 31 v))
        (setf (aref *dma-running* ch) 0)
        (unless (logbitp 31 old)
          (setf (aref *dma-at-src* ch) (logand (aref *dma-src* ch) #x0FFFFFFF)
                (aref *dma-at-dst* ch) (logand (aref *dma-dst* ch) #x0FFFFFFF)
                (aref *dma-left* ch) (dma-count v)
                (aref *dma-running* ch) 1)
          (case (dma-mode v)
            (0 (dma-run ch (aref *dma-left* ch)))
            (5 (dma-card-feed ch))
            (7 (dma-gx-feed ch))
            (t nil)))))
  nil)

(defun dma-trigger (mode)
  "every running channel that waits for MODE runs"
  (declare (type u8 mode))
  (dotimes (ch 4)
    (when (and (= (aref *dma-running* ch) 1) (= (dma-mode (aref *dma-cnt* ch)) mode))
      (case mode
        (5 (dma-card-feed ch))
        (4 (dma-run ch (min 128 (aref *dma-left* ch))))   ; a line of 256 pixels, two to a word
        (7 (dma-gx-feed ch))
        (t (dma-run ch (aref *dma-left* ch))))))
  nil)

(defun dma-reset ()
  (dotimes (ch 4)
    (setf (aref *dma-src* ch) 0 (aref *dma-dst* ch) 0 (aref *dma-cnt* ch) 0 (aref *dma-at-src* ch) 0
          (aref *dma-at-dst* ch) 0 (aref *dma-left* ch) 0 (aref *dma-fill* ch) 0 (aref *dma-running* ch) 0))
  nil)
