;;;; bios7tab.lisp - the BIOS7's sound tables: its calls GetSineTable, GetPitchTable, GetVolumeTable; hle's sound driver.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each table is worked out from its formula as the program is built:
;;;;
;;;; - the sine (1Ah), 64 entries: round(32767 sin(i pi / 128))
;;;; - the pitch (1Bh), 768 steps an octave: round(65536 (2^(i/768) - 1))
;;;; - the volume (1Ch), 724 steps of a tenth of a decibel, -72.3 dB to 0:
;;;;   round(128 d 10^((i - 723) / 200)), 127 at most, where d is the
;;;;   channel's divider: 16 below entry 483, 4 below 603, 2 below 663, then
;;;;   1. Entries 602, 662 and 722 are one less than that: 126, not 127.
;;;;
;;;; A run on a user's own machine that prints only the number of differences
;;;; gave 0 for each against the tables of that user's ARM7 BIOS.

(in-package :sys.nds)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun bios7-sine-entry (i) (round (* 32767 (sin (/ (* i 3.141592653589793d0) 128d0)))))
  (defun bios7-pitch-entry (i) (round (* 65536 (- (expt 2d0 (/ i 768d0)) 1d0))))
  (defun bios7-volume-entry (i)
    (let ((divider (cond ((< i 483) 16) ((< i 603) 4) ((< i 663) 2) (t 1))))
      (- (min 127 (round (* 128 divider (expt 10d0 (/ (- i 723) 200d0)))))
         (if (member i '(602 662 722)) 1 0)))))

(defmacro def-bios7-table (name n entry)
  "NAME: the N entries that ENTRY gives for 0 on, worked out as the program is built"
  `(progn
     (declaim (type (simple-array u32 (,n)) ,name))
     (defparameter ,name
       (make-array ,n :element-type '(unsigned-byte 32) :initial-contents ',(loop for i below n collect (funcall entry i))))))

(def-bios7-table *bios7-sine-table* 64 bios7-sine-entry)
(def-bios7-table *bios7-pitch-table* 768 bios7-pitch-entry)
(def-bios7-table *bios7-volume-table* 724 bios7-volume-entry)
