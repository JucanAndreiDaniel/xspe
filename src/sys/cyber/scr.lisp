;;;; scr.lisp - the Cyber 170's status and control register on channel 16 (and 36 for the second barrel).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [C170HR] 5-46 to 5-58 (table 5-15, table 5-16): seventeen 12-bit words
;;;; (bits 0 to 277 octal) that the PPs read and change through a channel
;;;; that is always active. A PP outputs one descriptor word (bits 9-11 the
;;;; function, bits 0-7 the word or the bit) and then inputs one answer:
;;;;
;;;;   0 read the word (bits 0-4)     4 set the bit
;;;;   1 test the bit (answer 0 or 1)  5 test the bit, then set it
;;;;   2 clear the bit                 6 clear all
;;;;   3 test the bit, then clear it   7 1 when one of bits 0-47 (octal) is set
;;;;
;;;; The answer of 2, 4 and 6 is 0. DCN executes but leaves the channel
;;;; active. The register sees the machine in some of its status bits, set
;;;; here when a word is read or tested:
;;;;
;;;;  - bits 74-107 (word 5): P of the PP that bits 120-123 select, when
;;;;    bit 123 (breakpoint mode) is clear; on channel 36 a PP of the second
;;;;    barrel;
;;;;  - bits 110-113 (word 6): the PP code a breakpoint locks: 0, as no
;;;;    breakpoint is made ([DTCYBER] scr_channel.c keeps them 0 too: a
;;;;    code there tells the software the machine is a 176);
;;;;  - bit 300: CP 0 stopped; bit 303: CP 0 in monitor mode.
;;;;
;;;; No error is ever made, so the error and syndrome bits stay 0. "Clear
;;;; all" clears every bit here; the manual keeps the read-only bits, which
;;;; are 0 anyway. Bits 260-266 (word 16, 17) tell an 865's software its
;;;; memory and its model ([DTCYBER] scr_channel.c; *unverified* against a
;;;; Cyber 800 manual): not done yet, as no machine here is an 865.
;;;; The 6000 series has no register (+SCR+ 0 in the model): the channel
;;;; stays an empty one.

(in-package :sys.cyber)

(defconstant +scr-words+ #o21)

(declaim (type (simple-array u32 (34)) *scr-reg*) (type (simple-array u8 (2)) *scr-pend*))
(defvar *scr-reg* (make-array 34 :element-type 'u32 :initial-element 0) "the two registers' words: channel 16's, then 36's")
(defvar *scr-pend* (make-array 2 :element-type 'u8 :initial-element 0) "1: the answer waits for the input")

(defun scr-index (ch)
  "0 for channel 16, 1 for 36"
  (declare (type u32 ch))
  (the u32 (if (= ch #o16) 0 1)))

(defun scr-bit-set (r bit v)
  "bit BIT of register R to V"
  (declare (type u32 r bit v))
  (let ((i (+ (* r +scr-words+) (floor bit 12))) (m (ash 1 (mod bit 12))))
    (setf (aref *scr-reg* i) (if (= v 0) (logand (aref *scr-reg* i) (logxor m #o7777)) (logior (aref *scr-reg* i) m))))
  nil)

(defun scr-bit (r bit)
  (declare (type u32 r bit))
  (the u32 (logand (ash (aref *scr-reg* (+ (* r +scr-words+) (floor bit 12))) (- (mod bit 12))) 1)))

(defun scr-live (r word)
  "the status bits of WORD in register R that see the machine"
  (declare (type u32 r word))
  (let ((base (* r +scr-words+)))
    (cond ((= word 5)
           (when (= (scr-bit r #o123) 0)
             (let ((pp (+ (logand (aref *scr-reg* (+ base #o12)) #o17) (* r #o12))))
               (setf (aref *scr-reg* (+ base 5))
                     (if (and (< (logand (aref *scr-reg* (+ base #o12)) #o17) #o12) (< pp +pp-count+)) (pp-pc pp) 0)))))
          ((= word 6) (setf (aref *scr-reg* (+ base 6)) (logand (aref *scr-reg* (+ base 6)) #o7760)))
          ((= word #o16)
           (when (= +scr+ 2)
             ;; 865 memory size bits (260-263 octal -> bits 8-11 of word 16 octal)
             (scr-bit-set r #o260 (if (>= *cm-words* #o1000000) 1 0))
             (scr-bit-set r #o261 (if (>= *cm-words* #o2000000) 1 0))))
          ((= word #o17)
           (when (= +scr+ 2)
             ;; 800-series model bit (264 octal -> bit 0 of word 17 octal)
             (scr-bit-set r #o264 1)))
          ((= word #o20)
           (scr-bit-set r #o300 (if (= (isa.cdc60:cdc60-stop *cp*) isa.cdc60:+stop-run+) 0 1))
           (scr-bit-set r #o303 (isa.cdc60:cdc60-mf *cp*)))
          (t nil)))
  nil)

(defun scr-seen (r bit)
  "bit BIT of register R as the machine stands"
  (declare (type u32 r bit))
  (scr-live r (floor bit 12))
  (scr-bit r bit))

(defcommands scr-descriptor
  :width 12 :with ((r u32)) :answers u32 :unknown (0)
  :doc "the descriptor word on register R -> the answer; a word or a bit that the register has not answers 0")

(definsn scr-descriptor read-word "000 ---- word:5" (:when (< word +scr-words+))
  (scr-live r word) (aref *scr-reg* (+ (* r +scr-words+) word)))
(definsn scr-descriptor test "001 - bit:8" (:when (< bit (* 12 +scr-words+))) (scr-seen r bit))
(definsn scr-descriptor clear "010 - bit:8" (:when (< bit (* 12 +scr-words+))) (scr-seen r bit) (scr-bit-set r bit 0) 0)
(definsn scr-descriptor test-clear "011 - bit:8" (:when (< bit (* 12 +scr-words+)))
  (let ((old (scr-seen r bit))) (scr-bit-set r bit 0) old))
(definsn scr-descriptor set "100 - bit:8" (:when (< bit (* 12 +scr-words+))) (scr-seen r bit) (scr-bit-set r bit 1) 0)
(definsn scr-descriptor test-set "101 - bit:8" (:when (< bit (* 12 +scr-words+)))
  (let ((old (scr-seen r bit))) (scr-bit-set r bit 1) old))
(definsn scr-descriptor clear-all "110 ---------"
  (dotimes (i +scr-words+) (setf (aref *scr-reg* (+ (* r +scr-words+) i)) 0)) 0)
(definsn scr-descriptor any-error "111 ---------" (:doc "1 when one of bits 0 to 47 (octal) is set")
  (let ((base (* r +scr-words+)))
    (if (or (/= (aref *scr-reg* base) 0) (/= (aref *scr-reg* (+ base 1)) 0)
            (/= (aref *scr-reg* (+ base 2)) 0) (/= (logand (aref *scr-reg* (+ base 3)) #o17) 0))
        1 0)))

(define-commands scr-descriptor :run scr-execute)

(defun scr-io (ch)
  "a descriptor on the channel: its answer in its place"
  (declare (type u32 ch))
  (let ((r (scr-index ch)))
    (when (and (= (aref *ch-full* ch) 1) (= (aref *scr-pend* r) 0))
      (setf (aref *ch-data* ch) (scr-execute r (logand (aref *ch-data* ch) #o7777))
            (aref *scr-pend* r) 1)))
  nil)

(defun scr-taken (ch)
  "the PP took the answer"
  (declare (type u32 ch))
  (setf (aref *scr-pend* (scr-index ch)) 0)
  nil)

;;; ---- 800-series maintenance channel (channel 17 when +SCR+ = 2) --------------------

(declaim (type u32 *mch-last-fc* *mch-word*))
(defparameter *mch-last-fc* 0)
(defparameter *mch-word* 0)

(defun mch-function (ch code)
  "800-series maintenance channel function: accept status/control codes cleanly"
  (declare (type u32 ch code))
  (setq *mch-last-fc* (logand code #o7777))
  (setf (aref *ch-fcode* ch) *mch-last-fc*)
  (the u32 +fc-accepted+))

(defun mch-io (ch)
  "maintenance channel I/O: consume output words, answer input with zero error status"
  (declare (type u32 ch))
  (if (= (aref *ch-full* ch) 1)
      (progn
        (setq *mch-word* (logand (aref *ch-data* ch) #o7777))
        (setf (aref *ch-full* ch) 0))
      (setf (aref *ch-data* ch) 0
            (aref *ch-full* ch) 1))
  nil)

(defun scr-deadstart ()
  "the registers cleared and their channels wired, on the models with them"
  (when (/= +scr+ 0)
    (dotimes (i (* 2 +scr-words+)) (setf (aref *scr-reg* i) 0))
    (setf (aref *scr-pend* 0) 0 (aref *scr-pend* 1) 0)
    (let ((n (if (> +pp-count+ #o12) 2 1)))
      (dotimes (r n)
        (let ((ch (if (= r 0) #o16 #o36)))
          (setf (aref *ch-eq* ch) +eq-scr+ (aref *ch-sel* ch) +eq-scr+
                (aref *ch-active* ch) 1 (aref *ch-full* ch) 0))))
    (when (= +scr+ 2)
      (setq *mch-last-fc* 0 *mch-word* 0)
      (setf (aref *ch-eq* #o17) +eq-mch+ (aref *ch-sel* #o17) 0
            (aref *ch-active* #o17) 0 (aref *ch-full* #o17) 0)))
  nil)
