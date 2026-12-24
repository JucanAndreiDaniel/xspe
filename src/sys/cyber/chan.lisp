;;;; chan.lisp - the channels of a CDC 6000 / Cyber 170 mainframe: their flags, the equipment on them, the PP's I/O.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A channel has two flags, active and full, and a 12-bit data word
;;;; ([C6000HR] section 3, [C170HR] 4-72 to 4-74). The PP instructions
;;;; (src/isa/cdc12/sem.lisp) call the functions of src/isa/cdc12/io.lisp,
;;;; defined here (XSPE_CDC12_IO OFF). The protocol is DtCyber's ([DTCYBER]
;;;; channel.c, pp.c; facts, no code):
;;;;
;;;;  - A function (FAN, FNC) on an inactive channel is offered to the
;;;;    equipment on the channel. Taken, the equipment is connected (*CH-SEL*)
;;;;    with the function (*CH-FCODE*); processed, it is done at once; refused
;;;;    by every equipment, the channel goes active and full, which the PP's
;;;;    program sees as no answer.
;;;;  - Output puts the word on the channel and sets full; the equipment
;;;;    takes it and clears full. Input takes the word the equipment put
;;;;    there, which clears full. The equipment does its part (CHAN-IO)
;;;;    whenever a PP looks at the channel.
;;;;  - Disconnecting an active channel tells the equipment, or empties the
;;;;    channel when none is connected.
;;;;
;;;; The equipment is one kind of unit set per channel (*CH-EQ*): the
;;;; deadstart panel on channel 0, the console, the tapes (679 or 669), the disks, the
;;;; status and control register (scr.lisp, always active), the
;;;; clock (always active and full: IAN reads the microsecond counter's low
;;;; 12 bits).

(in-package :sys.cyber)

(defconstant +chan-count+ 32)

(defconstant +fc-declined+ 0)
(defconstant +fc-accepted+ 1)
(defconstant +fc-processed+ 2)

(declaim (type (simple-array (unsigned-byte 8) (32)) *ch-active* *ch-full* *ch-eq* *ch-sel* *ch-disc*)
         (type (simple-array (unsigned-byte 32) (32)) *ch-data* *ch-fcode*))
(defvar *ch-active* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *ch-full* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *ch-eq* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *ch-sel* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))
;; disconnect after the next input word ([DTCYBER]'s discAfterInput: a status block's last word)
(defvar *ch-disc* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *ch-data* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *ch-fcode* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
;; a disconnect N rounds on, whether the PP takes the words or not ([DTCYBER]'s
;; delayDisconnect: the 669's general status), and how many channels have one
(declaim (type (simple-array (unsigned-byte 32) (32)) *ch-ddelay*) (type u32 *ch-delays*))
(defvar *ch-ddelay* (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ch-delays* 0)

(defun chan-delay-disc (ch n)
  "channel CH inactive N rounds from now"
  (declare (type u32 ch n))
  (when (= (aref *ch-ddelay* ch) 0) (setq *ch-delays* (+ *ch-delays* 1)))
  (setf (aref *ch-ddelay* ch) n)
  nil)

(defun chan-tick ()
  "a round of the delayed disconnects"
  (when (/= *ch-delays* 0)
    (dotimes (ch +chan-count+)
      (let ((d (aref *ch-ddelay* ch)))
        (when (/= d 0)
          (setf (aref *ch-ddelay* ch) (- d 1))
          (when (= d 1)
            (setq *ch-delays* (- *ch-delays* 1))
            (setf (aref *ch-active* ch) 0 (aref *ch-disc* ch) 0 (aref *ch-sel* ch) 0
                  (aref *ch-fcode* ch) 0))))))
  nil)

(declaim (type u64 *usec*))
(defparameter *usec* 0 "the machine's time: rounds of the barrel, a microsecond each")

;;; ---- the equipment, by kind ----------------------------------------------------------------------

(defmacro define-equipment (&rest kinds)
  "each of KINDS is (NAME NUMBER ...): +EQ-NAME+, what stands in *CH-EQ* and, connected, in *CH-SEL*, and what it does there
   on channel CH: :FUNCTION, function CODE offered to it -> +fc-...+ (none: declined); :IO, its part while it is connected, an
   output word taken or an input word put; :DISCONNECT, the channel let go"
  (flet ((arms (key) (loop for (nil number . does) in kinds
                           when (getf does key) collect (list number (getf does key)))))
    `(progn
       ,@(loop for (name number) in kinds collect `(defconstant ,(intern (format nil "+EQ-~A+" name)) ,number))
       (defun eq-function (ch code)
         "offer function CODE to channel CH's equipment -> +fc-...+"
         (declare (type u32 ch code))
         (the u32 (case (aref *ch-eq* ch) ,@(arms :function) (t +fc-declined+))))
       (defun chan-io (ch)
         "the connected equipment's part on channel CH: take an output word, put an input word"
         (declare (type u32 ch))
         (when (= (aref *ch-active* ch) 1) (case (aref *ch-sel* ch) ,@(arms :io) (t nil)))
         nil)
       (defun chan-disconnect-eq (ch)
         "channel CH let go: its connected equipment's part"
         (declare (type u32 ch))
         (case (aref *ch-sel* ch) ,@(arms :disconnect) (t nil))
         nil))))

(define-equipment
  (none 0 :disconnect (setf (aref *ch-full* ch) 0))
  (panel 1 :io (panel-io ch))
  (console 2 :function (dsp-function ch code) :io (dsp-io ch))
  (mt679 3 :function (mt-function ch code) :io (mt-io ch) :disconnect (mt-disconnect ch))
  (clock 4)
  (dd844 5 :function (dd-function ch code) :io (dd-io ch) :disconnect (dd-disconnect ch))
  (scr 6 :function +fc-accepted+ :io (scr-io ch))
  (mt669 7 :function (mt9-function ch code) :io (mt9-io ch) :disconnect (mt9-disconnect ch))
  (mch 8 :function (mch-function ch code) :io (mch-io ch)))

(defun chan-reset ()
  "every channel inactive and empty, nothing connected"
  (dotimes (ch +chan-count+)
    (setf (aref *ch-active* ch) 0 (aref *ch-full* ch) 0 (aref *ch-sel* ch) 0
          (aref *ch-disc* ch) 0 (aref *ch-data* ch) 0 (aref *ch-fcode* ch) 0 (aref *ch-ddelay* ch) 0))
  (setq *ch-delays* 0)
  nil)

;;; ---- the PP's side: src/isa/cdc12/io.lisp's functions ----------------------------------------

(defun isa.cdc12::cdc12-chan-active (cpu ch)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch) (ignore cpu))
  (the (unsigned-byte 32) (if (= (aref *ch-eq* ch) +eq-clock+) 1 (aref *ch-active* ch))))

(defun isa.cdc12::cdc12-chan-full (cpu ch)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch) (ignore cpu))
  (if (= (aref *ch-eq* ch) +eq-clock+)
      (the (unsigned-byte 32) 1)
      (progn
        (chan-io ch)
        (the (unsigned-byte 32) (aref *ch-full* ch)))))

(defun isa.cdc12::cdc12-chan-activate (cpu ch)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch) (ignore cpu))
  (setf (aref *ch-active* ch) 1)
  nil)

(defun isa.cdc12::cdc12-chan-disconnect (cpu ch)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch) (ignore cpu))
  (unless (or (= (aref *ch-eq* ch) +eq-clock+) (= (aref *ch-eq* ch) +eq-scr+))
    (setf (aref *ch-active* ch) 0)
    (chan-disconnect-eq ch))
  nil)

(defun isa.cdc12::cdc12-chan-function (cpu ch code)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch code) (ignore cpu))
  (setf (aref *ch-full* ch) 0)
  (let ((r (eq-function ch code)))
    (cond ((= r +fc-accepted+) (setf (aref *ch-sel* ch) (aref *ch-eq* ch)))
          ((= r +fc-processed+) (setf (aref *ch-sel* ch) 0))
          (t (setf (aref *ch-sel* ch) 0 (aref *ch-full* ch) 1 (aref *ch-active* ch) 1))))
  (the (unsigned-byte 32) 1))

(defun isa.cdc12::cdc12-chan-in (cpu ch)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch) (ignore cpu))
  (if (= (aref *ch-eq* ch) +eq-clock+)
      (the (unsigned-byte 32) (logand *usec* #o7777))
      (progn
        (when (= (aref *ch-full* ch) 0) (chan-io ch))
        (if (= (aref *ch-full* ch) 0)
            (the (unsigned-byte 32) #x10000)
            (let ((w (logand (aref *ch-data* ch) #o7777)))
              (setf (aref *ch-full* ch) 0)
              (when (= (aref *ch-eq* ch) +eq-scr+) (scr-taken ch))
              (when (= (aref *ch-disc* ch) 1)
                (setf (aref *ch-disc* ch) 0 (aref *ch-active* ch) 0 (aref *ch-sel* ch) 0))
              (the (unsigned-byte 32) w))))))

(defun isa.cdc12::cdc12-chan-out (cpu ch w)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) ch w) (ignore cpu))
  (if (= (aref *ch-active* ch) 0)
      (the (unsigned-byte 32) 0)
      (progn
        (when (= (aref *ch-full* ch) 1) (chan-io ch))
        (if (= (aref *ch-full* ch) 1)
            (the (unsigned-byte 32) 0)
            (progn
              (setf (aref *ch-data* ch) (logand w #o7777) (aref *ch-full* ch) 1)
              (chan-io ch)
              (the (unsigned-byte 32) 1))))))

;; the 160's normal channel: not on a PP
(defun isa.cdc12::cdc12-io-function (cpu code)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) code) (ignore cpu code))
  (the (unsigned-byte 32) 0))
(defun isa.cdc12::cdc12-io-in (cpu)
  (declare (type isa.cdc12:cdc12 cpu) (ignore cpu))
  (the (unsigned-byte 32) #x10000))
(defun isa.cdc12::cdc12-io-out (cpu w)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) w) (ignore cpu w))
  (the (unsigned-byte 32) 0))

;;; ---- central memory, the exchange --------------------------------------------------------------
;;;
;;; Central memory is the flat memory's words, 64 bits big-endian at 8 times
;;; the address (src/isa/cdc60/README.md), *CM-WORDS* of them: an address
;;; past them reads 0 and writes nothing. EXN exchanges the CP with the
;;; package at A (the CP's CDC60-EXCHANGE); MXN and MAN, on the models with
;;; them, only when the CP is not in monitor mode, and wait otherwise.

(declaim (type u32 *cm-words*))
(defparameter *cm-words* +cm-words-default+)

(defun isa.cdc12::cdc12-cm-read (cpu a)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) a) (ignore cpu))
  (let ((a (wrap 18 a)))
    (the (unsigned-byte 64) (if (< a *cm-words*) (wrap 60 (mem-read 64 (* 8 a) :be)) 0))))

(defun isa.cdc12::cdc12-cm-write (cpu a v)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) a) (type (unsigned-byte 64) v) (ignore cpu))
  (let ((a (wrap 18 a)))
    ;; --log 3: each word a PP writes, as DtCyber's cpuPpWriteMem log (a cross-check)
    (say 3 "cmw " (udec a) " " (hex (wrap 60 v) 15))
    (when (< a *cm-words*) (mem-write 64 (* 8 a) (wrap 60 v) :be)))
  nil)

(declaim (type u32 *xj-said*))
(defparameter *xj-said* 0)

;; --log 2: the first 64 exchanges, the package's address and the state taken in
(defun xj-say (a)
  (declare (type u32 a))
  (when (< *xj-said* 64)
    (setq *xj-said* (+ *xj-said* 1))
    (let ((cp *cp*))
      (say 2 "cyber: exchange at " (hex a 6) " round " (udec *rounds*) ": p " (hex (ash (isa.cdc60:cdc60-pc cp) -2) 6)
           " ra " (hex (isa.cdc60:cdc60-ra cp) 6) " fl " (hex (isa.cdc60:cdc60-fl cp) 6)
           " em " (hex (isa.cdc60:cdc60-em cp) 6) " mf " (udec (isa.cdc60:cdc60-mf cp)))))
  nil)

(defun isa.cdc12::cdc12-exchange (cpu a kind)
  (declare (type isa.cdc12:cdc12 cpu) (type (unsigned-byte 32) a kind) (ignore cpu))
  (let ((cp *cp*))
    (cond ((= kind 0) (isa.cdc60:cdc60-exchange cp (wrap 18 a) 0) (xj-say (wrap 18 a)) (the (unsigned-byte 32) 1))
          ((= (isa.cdc60:cdc60-mf cp) 1) (the (unsigned-byte 32) 0))
          (t (isa.cdc60:cdc60-exchange cp (if (= kind 2) (isa.cdc60:cdc60-ma cp) (wrap 18 a)) 1)
             (the (unsigned-byte 32) 1)))))

(defun isa.cdc12::cdc12-cp-address (cpu)
  (declare (type isa.cdc12:cdc12 cpu) (ignore cpu))
  (the (unsigned-byte 32) (wrap 18 (ash (isa.cdc60:cdc60-pc *cp*) -2))))

(defun cm-word (a)
  "central memory's word A, or 0 past its size"
  (declare (type u32 a))
  (the u64 (if (< a *cm-words*) (wrap 60 (mem-read 64 (* 8 a) :be)) 0)))
