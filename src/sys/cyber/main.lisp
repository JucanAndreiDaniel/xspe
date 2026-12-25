;;;; main.lisp - a CDC 6000 / Cyber 170 mainframe as a program: deadstart from a tape, the console's screens in a window.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The entry of the binary of XSPE_MACHINE=cdc6600 or cy175 (docs/run.md):
;;;; kit [options] TAPE. TAPE is a deadstart tape image (TAP form,
;;;; mt679.lisp), mounted on unit 0 of the tapes on the tape channel: a 679
;;;; on the Cyber 175, a 669 on the 6600 (mt669.lisp; --tape-ctl chooses),
;;;; with the panel's program for that controller (dstart.lisp).
;;;; The machine powers on and deadstarts (dstart.lisp): the panel's program
;;;; reads the tape's first record into PP 0, and the tape's loader goes on
;;;; from there. A frame is 20000 rounds of the barrel, 20 ms of the
;;;; machine's time: the console's screens are shown (show.lisp), a host key
;;;; is offered to the console's keyboard, and with --text-every N the
;;;; characters the console drew are printed as text every N frames.
;;;;
;;;; --hda .. --hdz name the disk units on the disk channel, in order
;;;; (the nearest thing the machine has to QEMU's hard disks); the disks
;;;; are not described yet (dd844.lisp): they are opened and kept.
;;;; --type TEXT types TEXT on the console's keyboard from frame --type-at
;;;; on, a key every 5 frames when the console has taken the last (a `;` is
;;;; the carriage return, a `~` waits 50 frames), for a run with no window or
;;;; a script.
;;;; --cm sets the central memory's size in words. The panel's word 10 (level, display, CMR deck)
;;;; comes from --ds-level and --cmr-deck.

(defpackage :sys.cyber.main
  (:use :cl :core :lib :sys.cyber :run))

(in-package :sys.cyber.main)

(declaim (type u64 *opt-cm* *opt-text* *opt-level* *opt-deck* *frames* *opt-type-at* *opt-mt* *mt-ctl* *type-next*)
         (type u32 *opt-type* *type-n* *type-at*)
         (type (simple-array u8 (256)) *type-buf*)
         (type (simple-array u32 (26)) *opt-hd*))
(defparameter *opt-cm* 0)
(defparameter *opt-text* 0)
(defparameter *opt-level* 0)
(defparameter *opt-deck* 1)
(defparameter *frames* 0)
(defparameter *opt-type* arg-none)
(defparameter *opt-type-at* 0)
(defparameter *opt-mt* 0)
(defparameter *mt-ctl* +mt-ctl+ "the tape controller on the tape channel: 669 or 679")
(defvar *type-buf* (make-array 256 :element-type 'u8 :initial-element 0) "--type's text")
(defparameter *type-n* 0 "its length")
(defparameter *type-at* 0 "the next character to type")
(defparameter *type-next* 0 "the frame it can be typed at")
(defvar *opt-hd* (make-array 26 :element-type 'u32 :initial-element arg-none))

(defconstant +frame-rounds+ 20000)

(define-machine-options "TAPE: a deadstart tape image (TAP form: 32-bit little-endian record lengths around each record)"
  (:shorthand "--hda" *opt-hd* "FILE" "a disk unit on the disk channel: --hda the first, --hdb the second (not described yet: kept)" :through "--hdz")
  (:number "--tape-ctl" *opt-mt* "N" "the tape controller: 669 or 679 (default: the model's), and the panel's program for it" :range (669 679))
  (:number "--cm" *opt-cm* "WORDS" "the central memory's size in 60-bit words (default: the model's; at most its maximum)")
  (:number "--ds-level" *opt-level* "N" "the deadstart level in the panel's word 10 (default 0)" :range (0 3))
  (:number "--cmr-deck" *opt-deck* "N" "the CMR deck number in the panel's word 10 (default 1: CMRD01)" :range (0 63))
  (:number "--text-every" *opt-text* "N" "every N frames, print the characters the console drew as text (default 0: never)")
  (:path "--type" *opt-type* "TEXT" "type TEXT on the console's keyboard (a ; is the carriage return, a ~ waits 50 frames)")
  (:number "--type-at" *opt-type-at* "N" "the frame --type starts at (default 0)"))

(defun ascii-to-console (c)
  "the console keyboard's code of character C, 0 for none ([DTCYBER] console.c's key codes, *unverified* against [C6000HR])"
  (declare (type u32 c))
  (the u32 (cond ((and (>= c 65) (<= c 90)) (- c 64))
                 ((and (>= c 97) (<= c 122)) (- c 96))
                 ((= c 48) #o33)
                 ((and (>= c 49) (<= c 57)) (+ #o34 (- c 49)))
                 ((= c 59) #o60) ((= c 32) #o62)
                 ((= c 43) #o45) ((= c 45) #o46) ((= c 42) #o47) ((= c 47) #o50)
                 ((= c 40) #o51) ((= c 41) #o52) ((= c 61) #o54) ((= c 44) #o56) ((= c 46) #o57)
                 (t 0))))

(defun read-type-text ()
  "--type's text into *TYPE-BUF*"
  (unless (= *opt-type* arg-none)
    (let* ((p (stage-alloc 256)) (n (host-arg *opt-type* p 255)))
      (declare (type s32 n))
      (when (> n 0)
        (dotimes (i n) (setf (aref *type-buf* i) (mem-read 8 (+ p i))))
        (setq *type-n* (wrap 32 n)))))
  nil)

(defun type-key ()
  "the next character of --type to the keyboard, 5 frames after the last from --type-at, when the last is taken; a ~ waits 50 frames"
  (when (and (< *type-at* *type-n*) (>= *frames* *opt-type-at*) (>= *frames* *type-next*) (= *key-in* 0))
    (let ((c (aref *type-buf* *type-at*)))
      (setq *type-at* (+ *type-at* 1))
      (if (= c 126)
          (setq *type-next* (+ *frames* 50))
          (setq *key-in* (ascii-to-console c) *type-next* (+ *frames* 5)))))
  nil)

(define-state :packages (:sys.cyber :sys.cyber.main))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3))
  (setq *cm-words* (if (or (= *opt-cm* 0) (> *opt-cm* +cm-words-max+)) +cm-words-default+ (wrap 32 *opt-cm*)))
  (setq *mt-ctl* (if (= *opt-mt* 669) 669 (if (= *opt-mt* 679) 679 +mt-ctl+)))
  (when (= *mt-ctl* 669) (panel-669))
  (setq *mt-pad* (if (= *mt-ctl* 669) 1 0))
  (panel-set 10 (logior (ash *opt-level* 9) (wrap 32 *opt-deck*)))
  nil)

(defun open-arg (i)
  "host argument I as a file -> its handle, or a negative number"
  (declare (type u32 i))
  (let* ((p (stage-alloc 4096)) (n (if (= i arg-none) -1 (host-arg i p 4000))))
    (declare (type s32 n))
    (if (<= n 0) -1 (host-file-open p (wrap 32 n)))))

(defun machine-size () (+ +scr-w+ (* 65536 +scr-h+)))
(defun machine-open () (present:present-video-mode +scr-w+ +scr-h+ +scr-w+ +scr-h+) 0)

(define-machine-counters :frames *frames* :insns (+ *pp-insns* *cp-insns*) :clock *usec* :loaded ((apply-options)))

(defun machine-peek (address)
  "central memory's word at ADDRESS / 8 as bytes, big-endian"
  (declare (type u32 address))
  (wrap 8 (ash (cm-word (ash address -3)) (- (* 8 (- 7 (logand address 7)))))))

(defun machine-boot ()
  (apply-options)
  (read-type-text)
  (cyber-power-on)
  (setf (aref *ch-eq* +chan-console+) 2 (aref *ch-eq* +chan-tape+) (if (= *mt-ctl* 669) +eq-mt669+ +eq-mt679+)
        (aref *ch-eq* +chan-clock+) 4 (aref *ch-eq* +chan-disk+) 5)
  (let ((h (open-arg *opt-image*)))
    (if (< h 0)
        (progn (say 0 "cyber: the deadstart tape does not open") fmt-e-io)
        (progn
          (mt-attach 0 h)
          (dotimes (u 26)
            (unless (= (aref *opt-hd* u) arg-none)
              (let ((d (open-arg (aref *opt-hd* u))))
                (if (< d 0)
                    (say 0 "cyber: disk " (udec u) " does not open")
                    (dd-attach u d)))))
          (deadstart)
          (say 1 "cyber: deadstart, " (udec +pp-count+) " PPs, " (udec *cm-words*) " words of central memory")
          fmt-ok))))

(defun machine-run (until)
  "a frame: +frame-rounds+ rounds, the screens shown, a key offered"
  (declare (type u64 until) (ignore until))
  (cyber-run +frame-rounds+)
  (setq *frames* (+ *frames* 1))
  (dsp-show)
  (dsp-frame-end)
  (sys.cyber::dsp-poll-keys)
  (type-key)
  (when (and (/= *opt-text* 0) (= (mod *frames* *opt-text*) 0))
    (say 0 "frame " (udec *frames*) " console:")
    (dsp-text-dump))
  (if (= *cyber-stop* 0)
      +run-go+
      (progn (say 0 "cyber: PP " (udec (- *cyber-stop* 1)) " stopped at " (hex (pp-pc (- *cyber-stop* 1)) 4)
                  " (an instruction its model refuses)")
             +run-fault+)))

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " pp " (udec *pp-insns*) " cp " (udec *cp-insns*) " pp0 p "
       (hex (pp-pc 0) 4))
  (let ((cp *cp*))
    (say 1 "  cp p " (hex (isa.cdc60:cdc60-pc cp) 6) " stop " (udec (isa.cdc60:cdc60-stop cp))
         " exit " (udec (isa.cdc60:cdc60-exitc cp)) " exc " (udec (isa.cdc60:cdc60-exc cp))
         " refused " (udec (isa.cdc60:cdc60-refused cp))
         " ra " (hex (isa.cdc60:cdc60-ra cp) 6) " fl " (hex (isa.cdc60:cdc60-fl cp) 6) " em " (hex (isa.cdc60:cdc60-em cp) 3)))
  (dotimes (k +pp-count+)
    (let ((p (pp-pc k)))
      (say 1 "  pp " (udec k) " p " (hex p 4) " a " (hex (pp-a k) 5) " state " (hex (pp-state k) 4)
           " p-1.. " (hex (pp-word k (+ p #o7777)) 4) " " (hex (pp-word k p) 4) " " (hex (pp-word k (+ p 1)) 4)))))

;; the control mode's trace N: the next N rounds (at most 4096) of PP 0, a line each: its P, the
;; word there, A and pp-state (a debugging aid; the frame count does not move)
(defun machine-trace (frames)
  (declare (type u64 frames))
  (let ((n (min 4096 (- frames *frames*))))
    (dotimes (i n)
      (sys.cyber::cyber-round)
      (let ((p (pp-pc 0)))
        (say 0 "  trace " (udec i) " pp0 p " (hex p 4) " w " (hex (pp-word 0 p) 4) " a " (hex (pp-a 0) 5)
             " state " (hex (pp-state 0) 2)))))
  0)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (say 0 "run: PP instructions " (udec *pp-insns*) ", CP instructions " (udec *cp-insns*)
       ", rounds " (udec *rounds*) ", console characters " (udec *dsp-chars*))
  (mt-say)
  (say-run-times *usec* real-us *frames* (+ *pp-insns* *cp-insns*))
  nil)

(define-machine-entry)
