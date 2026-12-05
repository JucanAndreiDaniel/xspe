;;;; ipu.lisp - the EE's IPU, the image processing unit at 10002000h: its registers, input FIFO and bit stream.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PS2TEK] "Image Processing Unit (IPU)" and [PCSX2] pcsx2/IPU (IPU.cpp,
;;;; IPU.h, IPU_Fifo.cpp, IPUdma.cpp). The IPU decodes MPEG-1 and MPEG-2
;;;; video for the EE, which parses the stream's headers itself and drives
;;;; the unit by commands:
;;;;   10002000h IPU_CMD   write: the command (code bits 28-31, option 0-27);
;;;;                       read: FDEC's or VDEC's result, bit 63 while it is
;;;;                       not there yet. With no such command it reads the
;;;;                       stream's next 32 bits ([PS2TEK]: games read it
;;;;                       before their first FDEC)
;;;;   10002010h IPU_CTRL  IFC 0-3 (quadwords in the input FIFO), OFC 4-7,
;;;;                       CBP 8-13, ECD 14, SCD 15, then what the EE sets:
;;;;                       IDP 16-17, AS 20, IVF 21, QST 22, MP1 23, the
;;;;                       picture type 24-26; RST 30 resets the unit, BUSY 31
;;;;   10002020h IPU_BP    BP 0-6 (the bit position in the quadword being
;;;;                       read), IFC 8-11, FP 16-17 (quadwords in the
;;;;                       unit's own buffer of two)
;;;;   10002030h IPU_TOP   the stream's next 32 bits, bit 63 while fewer
;;;;                       are there ([PS2TEK]; [PCSX2] keeps FDEC's last
;;;;                       result there instead)
;;;;   10007010h           the input FIFO, a quadword a write (the EE's own)
;;;; The stream comes by DMA channel 4 (toIPU) into the input FIFO of 8
;;;; quadwords, and from there into a buffer of two quadwords the bits are
;;;; read from, most significant bit of each byte first. The FIFO asks the
;;;; channel for data when a read finds it with one quadword or none, and
;;;; after a clear, and takes quadwords until it is full ([PCSX2]
;;;; IPU_Fifo_Input, DataRequested): so the channel moves a quadword at a
;;;; time and stops with the FIFO full, its MADR, QWC and TADR at what it
;;;; has moved, which the EE's library reads with IPU_BP to know where the
;;;; unit is in the stream.
;;;;
;;;; Commands described so far:
;;;;   0 BCLR   clears the input FIFO and the buffer, BP = option's bits 0-6
;;;;   3 VDEC   skips option's bits 0-5 of bits, then decodes one variable
;;;;            length code of the table option's bits 26-27 name: 0 the
;;;;            macroblock address increment, 1 the macroblock type (of
;;;;            IPU_CTRL's picture type), 2 a motion code, 3 a dual prime
;;;;            vector. IPU_CMD reads its value in bits 0-15 and the bits
;;;;            taken in 16-31, as [PCSX2] ipuVDEC gives them; a code of no
;;;;            table reads 0 and sets IPU_CTRL's ECD
;;;;   4 FDEC   skips option's bits 0-5 of bits, then IPU_CMD reads the next
;;;;            32 bits
;;;;   5 SETIQ  skips option's bits 0-5 of bits, then takes 64 bytes of the
;;;;            stream as a quantisation matrix: the intra one, or with
;;;;            option's bit 27 the non-intra one, in the stream's order
;;;;   6 SETVQ  takes 32 bytes of the stream as the 16 colours (16 bits
;;;;            each) PACK's 4-bit output indexes
;;;;   9 SETTH  keeps its two thresholds (bits 0-8 and 16-24)
;;;; A command ends at once when the stream holds what it needs; else the
;;;; unit stays busy until the channel or the FIFO brings it. Its end raises
;;;; INTC line 8. A command with no description here is said once with its
;;;; code, and the unit stays busy: the run shows where it stops.
;;;; The codes' tables are ISO/IEC 13818-2 Annex B's (B.1, B.2 to B.4, B.10,
;;;; B.11), a row for a code: its length, its bits, its value; each was
;;;; checked against [PCSX2] mpeg2_vlc.h's tables (MBA, MB_I, MB_P, MB_B,
;;;; MV_4, MV_10, DMV_2).
;;;; Not described yet: IDEC, BDEC, CSC, PACK, the output FIFO and DMA
;;;; channel 3; the time a command takes.

(in-package :sys.ps2)

(defconstant +ipu-line+ 8)

(declaim (type (simple-array (unsigned-byte 8) (128)) *ipu-fifo*)
         (type (simple-array (unsigned-byte 8) (32)) *ipu-buf*)
         (type (unsigned-byte 32) *ipu-ctrl* *ipu-cmd* *ipu-data* *ipu-th* *ipu-ifc* *ipu-fifo-at* *ipu-fp* *ipu-bp*
               *ipu-busy* *ipu-wait* *ipu-request* *ipu-dma-end* *ipu-said*))
(defparameter *ipu-fifo* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0)) ; 8 quadwords, a ring
(defparameter *ipu-buf* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))   ; the two being read
(defparameter *ipu-ctrl* 0)             ; the bits the EE sets, and ECD, SCD
(defparameter *ipu-cmd* #xFFFFFFFF)     ; the command written last; #xFFFFFFFF none
(defparameter *ipu-data* 0)             ; IPU_CMD's read
(defparameter *ipu-th* 0)               ; SETTH's thresholds
(defparameter *ipu-ifc* 0)              ; quadwords in the FIFO
(defparameter *ipu-fifo-at* 0)          ; the FIFO's oldest quadword, 0-7
(defparameter *ipu-fp* 0)               ; quadwords in the buffer, 0-2
(defparameter *ipu-bp* 0)               ; the bit position in the buffer, 0-127 between commands
(defparameter *ipu-busy* 0)             ; a command runs
(defparameter *ipu-wait* 0)             ; IPU_CMD's result is not there yet
(defparameter *ipu-request* 1)          ; the FIFO asks the channel for data
(defparameter *ipu-dma-end* 0)          ; the channel ends with the quadwords it has left
(defparameter *ipu-said* 0)             ; the commands with no description already said, a bit a code

(declaim (type (simple-array (unsigned-byte 8) (64)) *ipu-iq* *ipu-niq*)
         (type (simple-array (unsigned-byte 8) (32)) *ipu-vq*)
         (type (unsigned-byte 32) *ipu-pos*))
(defparameter *ipu-iq* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))   ; SETIQ's intra matrix
(defparameter *ipu-niq* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))  ; and non-intra one
(defparameter *ipu-vq* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))   ; SETVQ's 16 colours
(defparameter *ipu-pos* 0)              ; how far the command that runs has got (SETIQ, SETVQ: bytes taken)

(defun ipu-reset ()
  "the unit as the machine starts it"
  (setq *ipu-ctrl* 0 *ipu-cmd* #xFFFFFFFF *ipu-data* 0 *ipu-th* 0 *ipu-ifc* 0 *ipu-fifo-at* 0 *ipu-fp* 0 *ipu-bp* 0
        *ipu-busy* 0 *ipu-wait* 0 *ipu-request* 1 *ipu-dma-end* 0 *ipu-said* 0 *ipu-pos* 0)
  (dotimes (k 64) (setf (aref *ipu-iq* k) 0 (aref *ipu-niq* k) 0))
  (dotimes (k 32) (setf (aref *ipu-vq* k) 0))
  nil)

;;; ---- DMA channel 4, a quadword at a time ---------------------------------------------------------

(defun ipu-dma-finish ()
  "the toIPU channel has moved all it had: STR clears, its CIS is set"
  (setf (d-chcr 4) (logand (d-chcr 4) (lognot #x100)))
  (setf (d-stat) (logior (d-stat) (ash 1 4)))
  (dmac-cpcond0)
  nil)

(defun ipu-dma-tag ()
  "the channel's next source chain tag, at TADR: MADR, QWC and TADR as the tag says, CHCR's TAG -> nil"
  (let* ((tadr (d-tadr 4)) (f (dma-flat tadr)) (lo (qword-lo f))
         (qwc (ldb (byte 16 0) lo)) (id (ldb (byte 3 28) lo)) (addr (ldb (byte 32 32) lo))
         (after (wrap 32 (+ tadr 16))) (asp (ldb (byte 2 4) (d-chcr 4))))
    (declare (type (unsigned-byte 32) tadr f qwc id addr after asp) (type (unsigned-byte 64) lo))
    (setf (d-chcr 4) (dpb (ldb (byte 16 16) lo) (byte 16 16) (d-chcr 4)) (d-qwc 4) qwc)
    (case id
      (0 (setf (d-madr 4) addr (d-tadr 4) after) (setq *ipu-dma-end* 1))
      (1 (setf (d-madr 4) after (d-tadr 4) after))       ; cnt: TADR follows MADR as the data goes
      (2 (setf (d-madr 4) after (d-tadr 4) addr))
      ((3 4) (setf (d-madr 4) addr (d-tadr 4) after))
      (5 (setf (d-madr 4) after)
         (if (>= asp 2)
             (setq *ipu-dma-end* 1)
             (setf (dreg 4 (+ #x40 (* #x10 asp))) (wrap 32 (+ after (* 16 qwc)))
                   (d-chcr 4) (dpb (+ asp 1) (byte 2 4) (d-chcr 4))
                   (d-tadr 4) addr)))
      (6 (setf (d-madr 4) after)
         (if (= asp 0)
             (setq *ipu-dma-end* 1)
             (setf (d-chcr 4) (dpb (- asp 1) (byte 2 4) (d-chcr 4))
                   (d-tadr 4) (dreg 4 (+ #x40 (* #x10 (- asp 1)))))))
      (t (setf (d-madr 4) after) (setq *ipu-dma-end* 1)))
    (when (and (logbitp 31 lo) (logbitp 7 (d-chcr 4)))   ; IRQ with TIE: the chain stops after this tag's data
      (setq *ipu-dma-end* 1)))
  nil)

(defun ipu-dma-qword ()
  "the channel's next quadword into the input FIFO, which has room -> 1, or 0 when the channel has none to give
   (it is not started, or it has just ended)"
  (unless (logbitp 8 (d-chcr 4))
    (return-from ipu-dma-qword 0))
  (let ((tags 0))
    (declare (type (unsigned-byte 32) tags))
    (loop while (= (d-qwc 4) 0) do
      (when (or (= *ipu-dma-end* 1) (> tags 1000000))
        (ipu-dma-finish)
        (return-from ipu-dma-qword 0))
      (ipu-dma-tag)
      (setq tags (+ tags 1))))
  (let ((f (dma-flat (d-madr 4))) (to (* 16 (logand (+ *ipu-fifo-at* *ipu-ifc*) 7))))
    (declare (type (unsigned-byte 32) f to))
    (dotimes (k 16) (setf (aref *ipu-fifo* (+ to k)) (mem-read 8 (+ f k))))
    (setf (d-madr 4) (wrap 32 (+ (d-madr 4) 16)) (d-qwc 4) (- (d-qwc 4) 1))
    (when (= (ldb (byte 3 28) (d-chcr 4)) 1)             ; a cnt tag's TADR is where its data has got to
      (when (= (ldb (byte 2 2) (d-chcr 4)) 1) (setf (d-tadr 4) (d-madr 4))))
    (setq *ipu-ifc* (+ *ipu-ifc* 1) *dma-qwords* (+ *dma-qwords* 1)))
  (when (and (= (d-qwc 4) 0) (= *ipu-dma-end* 1))
    (ipu-dma-finish))
  1)

(defun ipu-fifo-fill ()
  "while the FIFO asks for data and has room: the channel's quadwords; full, it asks no more"
  (loop while (and (= *ipu-request* 1) (< *ipu-ifc* 8) (= (ipu-dma-qword) 1)))
  (when (= *ipu-ifc* 8) (setq *ipu-request* 0))
  nil)

(defun ipu-fifo-read (slot)
  "the FIFO's oldest quadword into the buffer's SLOT (0 or 1) -> 1, or 0 when the FIFO is empty. With one
   quadword or none it asks the channel for more first"
  (declare (type (unsigned-byte 32) slot))
  (when (<= *ipu-ifc* 1)
    (setq *ipu-request* 1)
    (ipu-fifo-fill)
    (when (= *ipu-ifc* 0) (return-from ipu-fifo-read 0)))
  (dotimes (k 16) (setf (aref *ipu-buf* (+ (* 16 slot) k)) (aref *ipu-fifo* (+ (* 16 *ipu-fifo-at*) k))))
  (setq *ipu-fifo-at* (logand (+ *ipu-fifo-at* 1) 7) *ipu-ifc* (- *ipu-ifc* 1))
  1)

;;; ---- the bit stream ------------------------------------------------------------------------------

(defun ipu-fill (bits)
  "the buffer holds BITS more bits from the position -> T, or NIL when the stream does not have them yet"
  (declare (type (unsigned-byte 32) bits))
  (loop while (< (* 128 *ipu-fp*) (+ *ipu-bp* bits)) do
    (when (= (ipu-fifo-read *ipu-fp*) 0) (return-from ipu-fill nil))
    (setq *ipu-fp* (+ *ipu-fp* 1)))
  t)

(defun ipu-advance (bits)
  "the position BITS bits on (up to 128): past the buffer's first quadword, the second takes its place"
  (declare (type (unsigned-byte 32) bits))
  (ipu-fill bits)
  (setq *ipu-bp* (+ *ipu-bp* bits))
  (when (>= *ipu-bp* 128)
    (setq *ipu-bp* (- *ipu-bp* 128))
    (if (= *ipu-fp* 2)
        (progn (dotimes (k 16) (setf (aref *ipu-buf* k) (aref *ipu-buf* (+ 16 k))))
               (setq *ipu-fp* 1))
        (setq *ipu-fp* (ipu-fifo-read 0))))
  nil)

(defun ipu-bits32 ()
  "the 32 bits at the position, the first the most significant; the buffer holds them (IPU-FILL 32)"
  (let* ((at (ash *ipu-bp* -3)) (shift (logand *ipu-bp* 7))
         (v (logior (ash (aref *ipu-buf* at) 32) (ash (aref *ipu-buf* (+ at 1)) 24) (ash (aref *ipu-buf* (+ at 2)) 16)
                    (ash (aref *ipu-buf* (+ at 3)) 8) (aref *ipu-buf* (logand (+ at 4) 31)))))
    (declare (type (unsigned-byte 32) at shift) (type (unsigned-byte 64) v))
    (ldb (byte 32 (- 8 shift)) v)))

(defun ipu-bits8 ()
  "the 8 bits at the position; the buffer holds them (IPU-FILL 8)"
  (let* ((at (ash *ipu-bp* -3)) (shift (logand *ipu-bp* 7)))
    (declare (type (unsigned-byte 32) at shift))
    (ldb (byte 8 (- 8 shift)) (logior (ash (aref *ipu-buf* at) 8) (aref *ipu-buf* (logand (+ at 1) 31))))))

(defun ipu-take-bytes (which n)
  "the stream's next bytes into table WHICH (0 SETIQ's intra matrix, 1 its non-intra one, 2 SETVQ's colours)
   until it has N of them, from *IPU-POS* on -> T, or NIL when the stream ran short (the command goes on from
   there)"
  (declare (type (unsigned-byte 32) which n))
  (loop while (< *ipu-pos* n) do
    (unless (ipu-fill 8) (return-from ipu-take-bytes nil))
    (let ((b (ipu-bits8)))
      (declare (type (unsigned-byte 8) b))
      (case which
        (0 (setf (aref *ipu-iq* *ipu-pos*) b))
        (1 (setf (aref *ipu-niq* *ipu-pos*) b))
        (t (setf (aref *ipu-vq* *ipu-pos*) b))))
    (ipu-advance 8)
    (setq *ipu-pos* (+ *ipu-pos* 1)))
  t)

;;; ---- VDEC's codes -------------------------------------------------------------------------------
;;; A table is rows of three: a code's length, its bits, its value.

(declaim (type (simple-array (unsigned-byte 8) (99)) *ipu-mbai*)
         (type (simple-array (unsigned-byte 8) (21)) *ipu-mb-p*)
         (type (simple-array (unsigned-byte 8) (33)) *ipu-mb-b*)
         (type (simple-array (unsigned-byte 8) (48)) *ipu-mv*))
;; B.1, the macroblock address increment, 1 to 33
(defparameter *ipu-mbai*
  (make-array 99 :element-type '(unsigned-byte 8) :initial-contents
              '(1 1 1  3 3 2  3 2 3  4 3 4  4 2 5  5 3 6  5 2 7  7 7 8  7 6 9  8 11 10  8 10 11  8 9 12  8 8 13  8 7 14
                8 6 15  10 23 16  10 22 17  10 21 18  10 20 19  10 19 20  10 18 21  11 35 22  11 34 23  11 33 24
                11 32 25  11 31 26  11 30 27  11 29 28  11 28 29  11 27 30  11 26 31  11 25 32  11 24 33)))
;; B.3, a P picture's macroblock types: the value is the modes, 1 intra, 2 pattern, 8 motion forward, 16 quant
(defparameter *ipu-mb-p*
  (make-array 21 :element-type '(unsigned-byte 8) :initial-contents
              '(1 1 10  2 1 2  3 1 8  5 3 1  5 2 26  5 1 18  6 1 17)))
;; B.4, a B picture's: 4 motion backward
(defparameter *ipu-mb-b*
  (make-array 33 :element-type '(unsigned-byte 8) :initial-contents
              '(2 2 12  2 3 14  3 2 4  3 3 6  4 2 8  4 3 10  5 3 1  5 2 30  6 3 26  6 2 22  6 1 17)))
;; B.10, a motion code's size, 1 to 16, after which its sign bit comes (the code 1 alone is 0)
(defparameter *ipu-mv*
  (make-array 48 :element-type '(unsigned-byte 8) :initial-contents
              '(2 1 1  3 1 2  4 1 3  6 3 4  7 5 5  7 4 6  7 3 7  9 11 8  9 10 9  9 9 10  10 17 11  10 16 12  10 15 13
                10 14 14  10 13 15  10 12 16)))

(defmacro ipu-vlc (table rows)
  "the row of TABLE (ROWS of them) whose code the stream's next bits are -> length + 256 * value, or 0 for none.
   The buffer holds 32 bits (IPU-FILL 32)"
  `(let ((bits (ipu-bits32)) (found 0))
     (declare (type (unsigned-byte 32) bits found))
     (dotimes (r ,rows)
       (let ((len (aref ,table (* 3 r))))
         (when (and (= found 0) (= (ldb (byte len (- 32 len)) bits) (aref ,table (+ (* 3 r) 1))))
           (setq found (logior len (ash (aref ,table (+ (* 3 r) 2)) 8))))))
     found))

(defun ipu-vdec ()
  "VDEC's code at the position, the buffer holding 32 bits -> IPU_CMD's read; the position is past the code"
  (let ((bits (ipu-bits32)) (pct (ldb (byte 3 24) *ipu-ctrl*)))
    (declare (type (unsigned-byte 32) bits pct))
    (case (ldb (byte 2 26) *ipu-cmd*)
      (0 ;; the macroblock address increment: 1 to 33 as its value, the escape 35, MPEG-1's stuffing 34
       (let ((f (ipu-vlc *ipu-mbai* 33)))
         (declare (type (unsigned-byte 32) f))
         (cond ((/= f 0) (ipu-advance (logand f 255)) (logior (ash f -8) (ash (logand f 255) 16)))
               ((= (ldb (byte 11 21) bits) 8) (ipu-advance 11) #xB0023)
               ((and (= (ldb (byte 11 21) bits) 15) (logbitp 23 *ipu-ctrl*)) (ipu-advance 11) #xB0022)
               (t 0))))
      (1 ;; the macroblock type of the picture type (0 as an I picture's): its modes, with frame motion (128) for a
         ;; type with motion; [PCSX2] GetMacroblockModes gives the code's length in bits 16-31 for a B picture's
         ;; alone, and so does this
       (case (if (= pct 0) 1 pct)
         (1 (cond ((logbitp 31 bits) (ipu-advance 1) 1)
                  ((logbitp 30 bits) (ipu-advance 2) 17)
                  (t 0)))
         (2 (let ((f (ipu-vlc *ipu-mb-p* 7)))
              (declare (type (unsigned-byte 32) f))
              (if (= f 0)
                  0
                  (let ((modes (ash f -8)))
                    (declare (type (unsigned-byte 32) modes))
                    (ipu-advance (logand f 255))
                    (if (logbitp 3 modes) (logior modes 128) modes)))))
         (3 (let ((f (ipu-vlc *ipu-mb-b* 11)))
              (declare (type (unsigned-byte 32) f))
              (if (= f 0)
                  0
                  (progn (ipu-advance (logand f 255))
                         (logior (ash f -8) 128 (ash (logand f 255) 16))))))
         (4 (ipu-advance 1) (if (logbitp 31 bits) #x10001 0))     ; a D picture's: its one bit is taken either way
         (t 0)))
      (2 ;; a motion code: 0, or its size with its sign, as a signed word, the size's length in bits 16-31
       (if (logbitp 31 bits)
           (progn (ipu-advance 1) #x10000)
           (let ((f (ipu-vlc *ipu-mv* 16)))
             (declare (type (unsigned-byte 32) f))
             (if (= f 0)
                 0
                 (let* ((len (logand f 255)) (size (ash f -8)) (negative (logbitp (- 31 len) bits)))
                   (declare (type (unsigned-byte 32) len size))
                   (ipu-advance (+ len 1))
                   (logior (if negative (wrap 32 (- size)) size) (ash len 16)))))))
      (t ;; a dual prime vector: 0, 1 or -1
       (cond ((not (logbitp 31 bits)) (ipu-advance 1) #x10000)
             ((not (logbitp 30 bits)) (ipu-advance 2) #x20001)
             (t (ipu-advance 2) #xFFFFFFFF))))))

;;; ---- commands --------------------------------------------------------------------------------------

(defun ipu-work ()
  "the command that runs goes on with what the stream holds: at its end the unit is free and INTC line 8 is
   raised; short of data it waits"
  (when (= *ipu-busy* 0) (return-from ipu-work nil))
  (let ((code (ldb (byte 4 28) *ipu-cmd*)))
    (declare (type (unsigned-byte 32) code))
    (case code
      (3 ;; the code needs 32 bits in the buffer, and after it IPU_TOP's 32 ([PCSX2] ipuVDEC)
         (when (= *ipu-pos* 0)
           (unless (ipu-fill 32) (return-from ipu-work nil))
           (setq *ipu-data* (ipu-vdec) *ipu-pos* 1)
           (when (= *ipu-data* 0) (setq *ipu-ctrl* (logior *ipu-ctrl* #x4000))))    ; ECD
         (unless (ipu-fill 32) (return-from ipu-work nil))
         (setq *ipu-wait* 0))
      (4 (unless (ipu-fill 32) (return-from ipu-work nil))
         (setq *ipu-data* (ipu-bits32) *ipu-wait* 0))
      (5 (unless (ipu-take-bytes (ldb (byte 1 27) *ipu-cmd*) 64) (return-from ipu-work nil)))
      (6 (unless (ipu-take-bytes 2 32) (return-from ipu-work nil)))
      (t (unless (logbitp code *ipu-said*)
           (setq *ipu-said* (logior *ipu-said* (ash 1 code)))
           (say 0 "ipu: command " (udec code) " (IPU_CMD " (hex *ipu-cmd* 8) ") has no description here yet: the unit "
                "stays busy (said once for this command)"))
         (return-from ipu-work nil))))
  (setq *ipu-busy* 0)
  (intc-raise +ipu-line+)
  nil)

(defun ipu-cmd-write (v)
  "a write of IPU_CMD"
  (declare (type (unsigned-byte 32) v))
  (let ((code (ldb (byte 4 28) v)))
    (declare (type (unsigned-byte 32) code))
    (setq *ipu-ctrl* (logand *ipu-ctrl* (lognot #xC000)) *ipu-cmd* v *ipu-wait* 0 *ipu-pos* 0)   ; ECD and SCD clear
    (case code
      (0 (setq *ipu-ifc* 0 *ipu-fifo-at* 0 *ipu-fp* 0 *ipu-bp* (logand v #x7F) *ipu-busy* 0 *ipu-request* 1)
         (ipu-fifo-fill)
         (intc-raise +ipu-line+))
      (9 (setq *ipu-th* (logand v #x01FF01FF) *ipu-busy* 0)
         (intc-raise +ipu-line+))
      (t (when (<= code 5) (ipu-advance (logand v #x3F)))
         (when (or (= code 3) (= code 4)) (setq *ipu-wait* 1))
         (setq *ipu-busy* 1)
         (ipu-work))))
  nil)

(defun ipu-soft-reset ()
  "IPU_CTRL's RST: the FIFO, the buffer and the command gone, the EE's bits of IPU_CTRL kept as [PCSX2] keeps
   them (and 07F33F00h); INTC line 8 is raised"
  (setq *ipu-ifc* 0 *ipu-fifo-at* 0 *ipu-fp* 0 *ipu-bp* 0 *ipu-request* 1 *ipu-th* 0
        *ipu-ctrl* (logand *ipu-ctrl* #x07F33F00) *ipu-cmd* #xFFFFFFFF *ipu-data* 0 *ipu-busy* 0 *ipu-wait* 0)
  (intc-raise +ipu-line+)
  nil)

;;; ---- the registers ----------------------------------------------------------------------------------

(defun ipu-read32 (p)
  "a 32-bit read at physical P, 10002000h-100020FFh"
  (declare (type (unsigned-byte 32) p))
  (case (logand p #xFF)
    (#x00 (let ((code (ldb (byte 4 28) *ipu-cmd*)))
            ;; no FDEC or VDEC: the stream's next 32 bits, when it has them
            (when (and (or (= *ipu-cmd* #xFFFFFFFF) (and (/= code 3) (/= code 4))) (ipu-fill 32))
              (setq *ipu-data* (ipu-bits32))))
          *ipu-data*)
    (#x04 (ash *ipu-wait* 31))
    (#x10 (logior (logand *ipu-ctrl* #x47F3C000) *ipu-ifc* (ash *ipu-busy* 31)))
    (#x20 (logior (logand *ipu-bp* #x7F) (ash *ipu-ifc* 8) (ash *ipu-fp* 16)))
    (#x30 (if (ipu-fill 32) (ipu-bits32) 0))
    (#x34 (if (ipu-fill 32) 0 #x80000000))
    (t 0)))

(defun ipu-write32 (p v)
  "a 32-bit write at physical P, 10002000h-100020FFh"
  (declare (type (unsigned-byte 32) p v))
  (case (logand p #xFF)
    (#x00 (ipu-cmd-write v))
    (#x10 (setq *ipu-ctrl* (logior (logand v #x47F30000) (logand *ipu-ctrl* #xC000)))
          (when (= (ldb (byte 2 16) *ipu-ctrl*) 3)
            (say 0 "ipu: IPU_CTRL's IDP 3 is no intra DC precision: it is 1 (9 bits), and 3 was given")
            (setq *ipu-ctrl* (dpb 1 (byte 2 16) *ipu-ctrl*)))
          (when (logbitp 30 v) (ipu-soft-reset)))
    (t nil))
  nil)

(defun ipu-fifo-write (lo hi)
  "the EE's write of a quadword to the input FIFO (10007010h): dropped when the FIFO is full"
  (declare (type (unsigned-byte 64) lo hi))
  (when (< *ipu-ifc* 8)
    (let ((to (* 16 (logand (+ *ipu-fifo-at* *ipu-ifc*) 7))))
      (declare (type (unsigned-byte 32) to))
      (dotimes (k 8)
        (setf (aref *ipu-fifo* (+ to k)) (ldb (byte 8 (* 8 k)) lo)
              (aref *ipu-fifo* (+ to 8 k)) (ldb (byte 8 (* 8 k)) hi))))
    (setq *ipu-ifc* (+ *ipu-ifc* 1))
    (when (= *ipu-ifc* 8) (setq *ipu-request* 0))
    (ipu-work))
  nil)

(defun ipu-dma-start ()
  "the toIPU channel was started (its STR written, or the DMAC let it go): in normal mode, or in a chain taken up
   again at a tag that ends it, it ends with the quadwords it has; the FIFO takes what it asks for, and a command
   that waited goes on"
  (let ((chcr (d-chcr 4)))
    (declare (type (unsigned-byte 32) chcr))
    (setq *ipu-dma-end*
          (cond ((/= (ldb (byte 2 2) chcr) 1) 1)
                ((= (d-qwc 4) 0) 0)
                ((or (= (ldb (byte 3 28) chcr) 0) (= (ldb (byte 3 28) chcr) 7)) 1)
                ((and (logbitp 31 chcr) (logbitp 7 chcr)) 1)
                (t 0))))
  (ipu-fifo-fill)
  (ipu-work)
  nil)
