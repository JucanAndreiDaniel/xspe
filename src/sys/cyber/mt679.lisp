;;;; mt679.lisp - 679 nine-track tape units on a channel: tape images read, as a deadstart tape and a data tape.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Four units on the channel's equipment 0. A unit holds a tape image in
;;;; the TAP form DtCyber writes: each record a 32-bit little-endian byte
;;;; count, the bytes, the count again; a count of 0 is a tape mark. In
;;;; packed mode a record's 8-bit frames go to the channel three frames to
;;;; two 12-bit words ([DTCYBER] mt679.c, mt679PackAndConvert's conversion 0).
;;;;
;;;; The functions (bits 9-11 the equipment, 0; [DTCYBER] mt679.c, facts,
;;;; no code; no 679 manual is at hand *(unverified)*):
;;;;   0000 clear unit    0001 release        0004 format unit (3 words out)
;;;;   0005, 0105 parity, density; 0006-0306 read clipping: taken, no effect
;;;;   0010 rewind        0110 rewind, unload  0011 stop motion
;;;;   0012, 0112, 0212 status: 16, 14 or 6 words in, the channel
;;;;        disconnected after the last
;;;;   0013 forespace     0113 backspace       0015, 0115 search tape mark
;;;;   0020+u connect unit u
;;;;   0120+u warmstart: unit u rewound, its first record read (packed)
;;;;   0040 read forward: the next record's words in; the channel goes
;;;;        inactive after the last
;;;;   0060 rewind on end of tape, 0061 wait for stop: taken, no effect
;;;; Writing is not described yet: a write function is refused, with alert.
;;;; The status word 1: 4000 alert, 0200 write enabled, 0100 nine track,
;;;; 0040 character fill, 0020 tape mark, 0010 end of tape, 0004 load point,
;;;; 0001 ready.

(in-package :sys.cyber)

(defconstant +mt-units+ 4)
(defconstant +mt-buf-words+ 65536)

(declaim (type (simple-array (signed-byte 32) (4)) *mt-h*)
         (type (simple-array u64 (4)) *mt-pos* *mt-size*)
         (type (simple-array u32 (4)) *mt-blk* *mt-flags* *mt-err*)
         (type (simple-array (unsigned-byte 16) (65536)) *mt-buf*)
         (type (simple-array (unsigned-byte 16) (17)) *mt-st*)
         (type s32 *mt-unit*)
         (type u32 *mt-len* *mt-at* *mt-st-left* *mt-fmt-left* *mt-stage* *mt-reads*))
(defvar *mt-h* (make-array 4 :element-type '(signed-byte 32) :initial-element -1))
(defvar *mt-pos* (make-array 4 :element-type 'u64 :initial-element 0))
(defvar *mt-size* (make-array 4 :element-type 'u64 :initial-element 0))
(defvar *mt-blk* (make-array 4 :element-type 'u32 :initial-element 0))
;; a unit's flags: bit 0 alert, 1 tape mark, 2 character fill, 3 end of tape
(defvar *mt-flags* (make-array 4 :element-type 'u32 :initial-element 0))
(defvar *mt-err* (make-array 4 :element-type 'u32 :initial-element 0))
(defvar *mt-buf* (make-array 65536 :element-type '(unsigned-byte 16) :initial-element 0))
(defvar *mt-st* (make-array 17 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *mt-unit* -1)
(defparameter *mt-len* 0)
(defparameter *mt-at* 0)
(defparameter *mt-st-left* 0)
(defparameter *mt-fmt-left* 0)
(defparameter *mt-stage* 0)
(defparameter *mt-reads* 0 "records read, for the summary")
;; the 669's ways of reading (mt669.lisp): an odd record padded with a frame of
;; 377 before packing, and a unit's conversion (0 packed, 1-3 a table of
;; *MT-RCONV*: a frame to a 6-bit character, bit 6 a flag)
(declaim (type u32 *mt-pad* *mt-frames*)
         (type (simple-array u8 (4)) *mt-conv*)
         (type (simple-array u8 (768)) *mt-rconv*))
(defparameter *mt-pad* 0)
(defparameter *mt-frames* 0 "the frames of the last record read")
(defvar *mt-conv* (make-array 4 :element-type 'u8 :initial-element 0))
(defvar *mt-rconv* (make-array 768 :element-type 'u8 :initial-element 0))

(defconstant +mtf-alert+ 1)
(defconstant +mtf-mark+ 2)
(defconstant +mtf-fill+ 4)
(defconstant +mtf-eot+ 8)
(defconstant +mtf-odd+ 16)
(defconstant +mtf-flag+ 32)
(defconstant +mt-stage-bytes+ 131080)

(defun mt-attach (unit h)
  "tape image handle H (open) in UNIT"
  (declare (type u32 unit) (type s32 h))
  (when (= *mt-stage* 0) (setq *mt-stage* (stage-alloc +mt-stage-bytes+)))
  (setf (aref *mt-h* unit) h (aref *mt-pos* unit) 0 (aref *mt-blk* unit) 0
        (aref *mt-size* unit) (wrap 64 (host-file-size (wrap 32 h))) (aref *mt-flags* unit) 0)
  nil)

(defun mt-ready (u) (declare (type s32 u)) (and (>= u 0) (>= (aref *mt-h* u) 0)))

(defun mt-u32-at (u off)
  "the little-endian 32-bit word at byte OFF of unit U's image, or #xFFFFFFFF past its end"
  (declare (type s32 u) (type u64 off))
  (if (> (+ off 4) (aref *mt-size* u))
      (the u32 #xFFFFFFFF)
      (progn
        (host-file-read (wrap 32 (aref *mt-h* u)) off *mt-stage* 4)
        (the u32 (mem-read 32 *mt-stage* :le)))))

(defun mt-read-converted (u n)
  "the N frames in the stage through unit U's conversion table: two characters to a word"
  (declare (type s32 u) (type u32 n))
  (let ((base (* 256 (- (aref *mt-conv* u) 1))) (w 0))
    (declare (type u32 base w))
    (dotimes (i n)
      (let ((c (aref *mt-rconv* (+ base (mem-read 8 (+ *mt-stage* i))))))
        (when (/= (logand c #o100) 0)
          (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-alert+ +mtf-flag+)))
        (if (= (logand i 1) 0)
            (setf (aref *mt-buf* w) (ash (logand c #o77) 6))
            (progn (setf (aref *mt-buf* w) (logior (aref *mt-buf* w) (logand c #o77)))
                   (setq w (+ w 1))))))
    (when (= (logand n 1) 1)
      (setq w (+ w 1))
      (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-odd+)))
    (setq *mt-len* w *mt-reads* (+ *mt-reads* 1)))
  nil)

(defun mt-read-packed (u n0)
  "the N0 frames in the stage packed, three frames to two words; on the 669 an odd record padded"
  (declare (type s32 u) (type u32 n0))
  (let ((n n0) (w 0) (i 0))
    (declare (type u32 n w i))
    (when (and (= *mt-pad* 1) (= (logand n0 1) 1))
      (mem-write 8 (+ *mt-stage* n0) #xFF)
      (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-odd+))
      (setq n (+ n0 1)))
    (loop
      (when (>= i n) (return))
      (let ((c1 (mem-read 8 (+ *mt-stage* i))) (c2 (mem-read 8 (+ *mt-stage* i 1)))
            (c3 (mem-read 8 (+ *mt-stage* i 2))))
        (setf (aref *mt-buf* w) (logand (logior (ash c1 4) (ash c2 -4)) #o7777)
              (aref *mt-buf* (+ w 1)) (logand (logior (ash c2 8) c3) #o7777))
        (setq w (+ w 2) i (+ i 3))))
    (let ((r (mod n 3)))
      (cond ((= r 1) (setq w (- w 1)))
            ((and (= r 2) (= *mt-pad* 0))
             (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-fill+)))
            (t nil)))
    (setq *mt-len* w *mt-reads* (+ *mt-reads* 1)))
  nil)

(defun mt-read-record (u)
  "the next record of unit U into *MT-BUF* (*MT-LEN* words), or a tape mark (flag) or the end"
  (declare (type s32 u))
  (setq *mt-len* 0 *mt-at* 0)
  (let* ((pos (aref *mt-pos* u)) (n (mt-u32-at u pos)))
    (cond ((= n #xFFFFFFFF)
           (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) (if (= pos 0) +mtf-alert+ +mtf-mark+))))
          ((= n 0)
           (setf (aref *mt-pos* u) (+ pos 4)
                 (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-mark+)
                 (aref *mt-blk* u) (+ (aref *mt-blk* u) 1)))
          ((> n (- +mt-stage-bytes+ 8))
           (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-alert+)))
          (t
           ;; the trailer, after a pad byte in an image that pads odd records;
           ;; looked at first, as MT-U32-AT reads through the stage
           (let ((next (+ pos 8 n)))
             (when (and (/= (mt-u32-at u (+ pos 4 n)) n) (= (mt-u32-at u (+ pos 5 n)) n))
               (setq next (+ next 1)))
             (setf (aref *mt-pos* u) next))
           (host-file-read (wrap 32 (aref *mt-h* u)) (+ pos 4) *mt-stage* n)
           (mem-write 16 (+ *mt-stage* n) 0)
           (setq *mt-frames* n)
           (if (/= (aref *mt-conv* u) 0)
               (mt-read-converted u n)
               (mt-read-packed u n))
           (setf (aref *mt-blk* u) (+ (aref *mt-blk* u) 1)))))
  nil)

(defun mt-skip-record (u)
  "forespace: past the next record or tape mark"
  (declare (type s32 u))
  (mt-read-record u)
  (setq *mt-len* 0)
  nil)

(defun mt-backspace (u)
  "back over the record before the position"
  (declare (type s32 u))
  (let ((pos (aref *mt-pos* u)))
    (when (>= pos 4)
      (let ((n (mt-u32-at u (- pos 4))))
        (setf (aref *mt-pos* u) (if (= n 0) (- pos 4) (if (>= pos (+ n 8)) (- pos (+ n 8)) 0)))
        (when (> (aref *mt-blk* u) 0) (setf (aref *mt-blk* u) (- (aref *mt-blk* u) 1))))))
  nil)

(defun mt-status (u)
  "the status words 1-16 of unit U ([DTCYBER] mt679SetupStatus's layout)"
  (declare (type s32 u))
  (dotimes (i 17) (setf (aref *mt-st* i) 0))
  (when (>= u 0)
    (let ((f (aref *mt-flags* u)))
      (setf (aref *mt-st* 1)
            (logior #o100
                    (if (/= (logand f +mtf-alert+) 0) #o4000 0)
                    (if (/= (logand f +mtf-fill+) 0) #o40 0)
                    (if (/= (logand f +mtf-mark+) 0) #o20 0)
                    (if (/= (logand f +mtf-eot+) 0) #o10 0)
                    (if (= (aref *mt-blk* u) 0) #o4 0)
                    (if (mt-ready u) 1 0))
            (aref *mt-st* 3) (aref *mt-err* u)
            (aref *mt-st* 8) #o1000
            (aref *mt-st* 10) #o500 (aref *mt-st* 11) #o4072 (aref *mt-st* 13) #o43
            (aref *mt-st* 14) #o132 (aref *mt-st* 16) #o40)))
  nil)

(defun mt-reset-status (u)
  (declare (type s32 u))
  (when (>= u 0) (setf (aref *mt-flags* u) 0 (aref *mt-err* u) 0))
  nil)

(defun mt-connect (u)
  "unit U is the one the functions go to, or none when no tape is in it -> +fc-...+"
  (declare (type u32 u))
  (if (>= (aref *mt-h* u) 0)
      (progn (setq *mt-unit* u) (mt-reset-status *mt-unit*) +fc-processed+)
      (progn (setq *mt-unit* -1) +fc-declined+)))

(defun mt-status-open (ch u n)
  "the status words of unit U, the last N of them to go in on channel CH -> +fc-accepted+"
  (declare (type u32 ch n) (type s32 u))
  (setf (aref *ch-fcode* ch) #o12)
  (setq *mt-st-left* n)
  (mt-status u)
  +fc-accepted+)

(defcommands mt679-format
  :width 12
  :doc "the first word of a format unit: the unit, selected when its bit says so")

(definsn mt679-format select "------- 1 -- unit:2"
  (when (mt-ready unit)
    (setq *mt-unit* unit)))
(define-commands mt679-format :run mt-format-word)

(defcommands mt679
  :width 12 :with ((ch u32) (u s32)) :answers u32
  :unknown ((when (>= u 0) (setf (aref *mt-flags* u) (logior (aref *mt-flags* u) +mtf-alert+)
                                 (aref *mt-err* u) #o30))
            +fc-declined+)
  :doc "the 679's function codes on channel CH, unit U connected (-1: none) -> +fc-...+")

(definsn mt679 other-equipment "equipment:3!000 ---------" (:doc "no unit of this controller")
  +fc-declined+)
(definsn mt679 clear-unit "000000000000"
  (setq *mt-len* 0) (mt-reset-status u) +fc-processed+)
(definsn mt679 release "000000000001"
  (mt-reset-status u) (setq *mt-unit* -1) +fc-processed+)
(definsn mt679 format-unit "000000000100" (:doc "three words out")
  (:then ((mt-format-word v) 0)
         (:times 2 0))
  (setf (aref *ch-fcode* ch) #o4)
  (setq *mt-fmt-left* (mt-code-words ch u #o4))
  +fc-accepted+)
(definsn mt679 set-parity "00000 - 000101" (:doc "0005, 0105: parity, density; no effect")
  (mt-reset-status u) +fc-processed+)
(definsn mt679 clipping "000 --- 000110" (:doc "0006-0306: read clipping; no effect")
  (mt-reset-status u) +fc-processed+)
(definsn mt679 rewind "000000001000"
  (when (mt-ready u)
    (mt-reset-status u)
    (setf (aref *mt-pos* u) 0 (aref *mt-blk* u) 0))
  +fc-processed+)
(definsn mt679 unload "000001001000" (:doc "rewind, unload")
  (when (mt-ready u)
    (setf (aref *mt-pos* u) 0 (aref *mt-blk* u) 0 (aref *mt-h* u) -1))
  +fc-processed+)
(definsn mt679 stop-motion "000000001001"
  +fc-processed+)
(definsn mt679 rewind-at-end "000000110000" (:doc "rewind on end of tape; no effect")
  +fc-processed+)
(definsn mt679 wait-stop "000000110001" (:doc "wait for stop; no effect")
  +fc-processed+)
(definsn mt679 status "000000001010" (:doc "0012: the 16 status words in")
  (mt-status-open ch u 16))
(definsn mt679 status-14 "000001001010" (:doc "0112: the last 14")
  (mt-status-open ch u 14))
(definsn mt679 status-6 "000010001010" (:doc "0212: the last 6")
  (mt-status-open ch u 6))
(definsn mt679 forespace "000000001011"
  (when (mt-ready u) (mt-reset-status u) (mt-skip-record u))
  +fc-processed+)
(definsn mt679 backspace "000001001011"
  (when (mt-ready u) (mt-reset-status u) (mt-backspace u))
  +fc-processed+)
(definsn mt679 search-mark "000000001101" (:doc "forespace to a tape mark")
  (when (mt-ready u)
    (mt-reset-status u)
    (loop
      (mt-skip-record u)
      (when (/= (logand (aref *mt-flags* u) (logior +mtf-mark+ +mtf-alert+)) 0) (return))))
  +fc-processed+)
(definsn mt679 connect "0000000100 unit:2"
  (mt-connect unit))
(definsn mt679 warmstart "0000010100 unit:2" (:doc "the unit rewound, its first record read")
  (if (>= (aref *mt-h* unit) 0)
      (progn (setq *mt-unit* unit)
             (setf (aref *mt-pos* unit) 0 (aref *mt-blk* unit) 0)
             (mt-reset-status unit)
             (mt-read-record unit)
             (setf (aref *ch-fcode* ch) #o40)
             +fc-accepted+)
      (progn (setq *mt-unit* -1) +fc-declined+)))
(definsn mt679 read-forward "000000100000" (:doc "the next record's words in")
  (if (mt-ready u)
      (progn (mt-reset-status u) (mt-read-record u) (setf (aref *ch-fcode* ch) #o40) +fc-accepted+)
      +fc-processed+))
(define-commands mt679 :run mt-code :takes mt-code-words :item mt-code-word)

(defun mt-function (ch code)
  (declare (type u32 ch code))
  (setf (aref *ch-fcode* ch) 0)
  (mt-code ch *mt-unit* (wrap 12 code)))

;; the function code that is left on the channel says what its data words are
(defun mt-io (ch)
  (declare (type u32 ch))
  (command-case mt679 (wrap 12 (aref *ch-fcode* ch))
    ((read-forward)
     (when (= (aref *ch-full* ch) 0)
       (if (>= *mt-at* *mt-len*)
           (setf (aref *ch-active* ch) 0 (aref *ch-sel* ch) 0)
           (progn (setf (aref *ch-data* ch) (aref *mt-buf* *mt-at*) (aref *ch-full* ch) 1)
                  (setq *mt-at* (+ *mt-at* 1))))))
    ((status)
     (when (and (= (aref *ch-full* ch) 0) (> *mt-st-left* 0))
       (setf (aref *ch-data* ch) (aref *mt-st* (- 17 *mt-st-left*)) (aref *ch-full* ch) 1)
       (setq *mt-st-left* (- *mt-st-left* 1))
       (when (= *mt-st-left* 0) (setf (aref *ch-disc* ch) 1 (aref *ch-fcode* ch) 0))))
    ((format-unit)
     (when (= (aref *ch-full* ch) 1)
       (mt-code-word ch *mt-unit* insn (- (mt-code-words ch *mt-unit* insn) *mt-fmt-left*)
                     (wrap 12 (aref *ch-data* ch)))
       (setq *mt-fmt-left* (- *mt-fmt-left* 1))
       (when (= *mt-fmt-left* 0) (setf (aref *ch-fcode* ch) 0))
       (setf (aref *ch-full* ch) 0))))
  nil)

(defun mt-disconnect (ch)
  (declare (type u32 ch))
  (setf (aref *ch-full* ch) 0 (aref *ch-sel* ch) 0 (aref *ch-fcode* ch) 0)
  nil)

(defun mt-say ()
  (say 1 "tapes: " (udec *mt-reads*) " records read; unit 0 at block " (udec (aref *mt-blk* 0)))
  nil)
