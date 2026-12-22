;;;; dma7.lisp - the ARM7's four DMA channels (DMA 4-7): its 040000B0h-040000DFh.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For an ARM7 that runs its program (arm7cpu.lisp). The registers are laid
;;;; out as the ARM9's (dma.lisp) but for the count, bits 0-13 of the control
;;;; (channel 3: 0-15; 0 is the most plus 1), and the start mode, bits 28-29:
;;;; 0 at once, 1 the vertical blank, 2 the card's data, 3 a wireless
;;;; interrupt (channels 0 and 2) or the GBA slot (1 and 3). The facts are
;;;; [MELONDS] src/DMA.cpp's (the constructor's CountMask, WriteCnt, Start,
;;;; Run7); mode 3's two sources are GBATEK's *(unverified)*.
;;;;
;;;; A transfer runs whole when it starts, as the ARM9's (the board keeps no
;;;; bus time, and the ARM7's clock does not count it). Its accesses are the
;;;; ARM7's own (bus7.lisp): the work RAM and the registers it sees. A
;;;; destination or source step of 3 goes up from the address written, at
;;;; each start. At the end a channel without the repeat bit (25) turns off;
;;;; one with it stays on and takes its count again at the next start (at
;;;; once, mode 0: there is none).
;;;;
;;;; Mode 2 takes a card's words as they come, a block at a time
;;;; (DMA7-CARD), its count going on over blocks. Mode 3 copies nothing: the
;;;; wireless and the GBA slot are not described. A channel so started is
;;;; said once and stays on.

(in-package :sys.nds)

(declaim (type (simple-array u32 (4)) *dma7-src* *dma7-dst* *dma7-cnt* *dma7-at-src* *dma7-at-dst* *dma7-left*)
         (type u64 *dma7-units*))
(defparameter *dma7-src* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma7-dst* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma7-cnt* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma7-at-src* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma7-at-dst* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *dma7-left* (make-array 4 :element-type 'u32 :initial-element 0))  ; the units to go
(defparameter *dma7-units* 0)            ; halfwords and words moved, for the summary

(defun dma7-reset ()
  (dotimes (ch 4)
    (setf (aref *dma7-src* ch) 0 (aref *dma7-dst* ch) 0 (aref *dma7-cnt* ch) 0
          (aref *dma7-at-src* ch) 0 (aref *dma7-at-dst* ch) 0 (aref *dma7-left* ch) 0))
  (setq *dma7-units* 0)
  nil)

(defun dma7-count (ch c)
  "the units the control C of channel CH asks for"
  (declare (type u8 ch) (type u32 c))
  (let* ((most (if (= ch 3) #xFFFF #x3FFF)) (n (logand c most)))
    (declare (type u32 most n))
    (if (= n 0) (+ most 1) n)))

(defun dma7-run (ch count)
  "COUNT units of channel CH now, on the ARM7's bus; when none is left its end: off without the repeat bit, else its
   count again, and its interrupt"
  (declare (type u8 ch) (type u32 count))
  (let* ((c (aref *dma7-cnt* ch)) (width (if (logbitp 26 c) 32 16)) (bytes (if (logbitp 26 c) 4 2))
         (to (ldb (byte 2 21) c)) (from (ldb (byte 2 23) c)) (cpu *running-cpu*)
         (s (logand (aref *dma7-at-src* ch) (lognot (- bytes 1))))
         (d (logand (aref *dma7-at-dst* ch) (lognot (- bytes 1)))))
    (declare (type u32 s d bytes) (type u8 width to from cpu))
    ;; the ARM7's interrupt and timer registers are the running CPU's (io7.lisp): at the vertical blank the ARM9 is it
    (when (= cpu 0) (board-cpu-switch 1))
    (dotimes (i count)
      (bus7-write width d (bus7-read width s))
      (setq s (wrap 32 (case from ((0 3) (+ s bytes)) (1 (- s bytes)) (t s)))
            d (wrap 32 (case to ((0 3) (+ d bytes)) (1 (- d bytes)) (t d)))))
    (when (= cpu 0) (board-cpu-switch 0))
    (setq *dma7-units* (+ *dma7-units* count))
    (setf (aref *dma7-at-src* ch) s (aref *dma7-at-dst* ch) d)
    (if (< count (aref *dma7-left* ch))
        (setf (aref *dma7-left* ch) (- (aref *dma7-left* ch) count))
        (progn
          (setf (aref *dma7-left* ch) (dma7-count ch c))
          (when (= from 3) (setf (aref *dma7-at-src* ch) (aref *dma7-src* ch)))
          (when (= to 3) (setf (aref *dma7-at-dst* ch) (aref *dma7-dst* ch)))
          (unless (logbitp 25 c) (setf (aref *dma7-cnt* ch) (logand c #x7FFFFFFF)))
          (when (logbitp 30 c) (board-irq-raise-cpu 1 (+ +irq-dma0+ ch))))))
  nil)

(defmacro dma7-waits (ch mode)
  "channel CH is on and waits for MODE"
  `(let ((c (aref *dma7-cnt* ,ch))) (and (logbitp 31 c) (= (ldb (byte 2 28) c) ,mode))))

(defun dma7-card ()
  "a card's block is there, the slot the ARM7's: the channels that wait for it take its words"
  (dotimes (ch 4)
    (loop while (and (dma7-waits ch 2) (>= *card-left* 4))
          do (let ((units (if (logbitp 26 (aref *dma7-cnt* ch)) (ash *card-left* -2) (ash *card-left* -1)))
                   (was *card-left*))
               (declare (type u32 units was))
               (dma7-run ch (min units (aref *dma7-left* ch)))
               ;; a round that took nothing from the card (its source is elsewhere) is the last (dma.lisp's rule)
               (when (= *card-left* was) (return)))))
  nil)

(defun dma7-vblank ()
  "the vertical blank began: the channels that wait for it run"
  (dotimes (ch 4)
    (when (dma7-waits ch 1) (dma7-run ch (aref *dma7-left* ch))))
  nil)

(defun dma7-control-write (ch v)
  "channel CH's control written whole: a channel turned on starts"
  (declare (type u8 ch) (type u32 v))
  (let ((old (aref *dma7-cnt* ch)))
    (setf (aref *dma7-cnt* ch) v)
    (when (and (logbitp 31 v) (not (logbitp 31 old)))
      (setf (aref *dma7-at-src* ch) (aref *dma7-src* ch) (aref *dma7-at-dst* ch) (aref *dma7-dst* ch)
            (aref *dma7-left* ch) (dma7-count ch v))
      (case (ldb (byte 2 28) v)
        (0 (dma7-run ch (aref *dma7-left* ch)))
        (1 nil)
        (2 (when (= (card-cpu) 1) (dma7-card)))
        (t (when (once 6)
             (say 0 "nds: the ARM7 starts its DMA channel " (udec ch) " in mode 3 (the wireless or the GBA slot),"
                  " which it does not reach here: nothing is copied"))))))
  nil)

(defun dma7-read (r)
  "the halfword at R, 0 to 2Eh, of the channels' registers"
  (declare (type u32 r))
  (let* ((ch (floor r 12)) (q (- r (* 12 ch)))
         (w (cond ((< q 4) (aref *dma7-src* ch)) ((< q 8) (aref *dma7-dst* ch)) (t (aref *dma7-cnt* ch)))))
    (declare (type u32 ch q w))
    (if (logbitp 1 q) (ash w -16) (logand w #xFFFF))))

(defun dma7-write (r v mask)
  "the bits MASK of V to the halfword at R of the channels' registers"
  (declare (type u32 r) (type u16 v mask))
  (let* ((ch (floor r 12)) (q (- r (* 12 ch))) (sh (if (logbitp 1 q) 16 0))
         (m (ash (the u32 mask) sh)) (n (logand (ash (the u32 v) sh) m)))
    (declare (type u32 ch q m n) (type u8 sh))
    (cond ((< q 4) (setf (aref *dma7-src* ch) (logior (logand (aref *dma7-src* ch) (lognot m)) n)))
          ((< q 8) (setf (aref *dma7-dst* ch) (logior (logand (aref *dma7-dst* ch) (lognot m)) n)))
          (t (dma7-control-write ch (logior (logand (aref *dma7-cnt* ch) (lognot m)) n)))))
  nil)
