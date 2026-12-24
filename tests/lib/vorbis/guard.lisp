;;;; guard.lisp - the decoder's memory accesses checked, for vorbis_fuzz.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An index outside a static array traps in every build, but a read or a
;;;; write of the guest's memory or of the wide space goes to a mapped place
;;;; and never does. This file is loaded before src/lib/ogg.lisp and
;;;; src/lib/vorbis and shadows their access macros, so that each access they
;;;; make is held to what it may touch:
;;;; - the Ogg reader reads the file, and writes the packet's buffer;
;;;; - the decoder reads the packet that the Ogg reader just gave it;
;;;; - the decoder writes from the start of the samples' buffer, and as many
;;;;   bytes as it says (the driver compares *GUARD-WRITTEN*).
;;;; The first access outside is said, and the program ends with status 1. An
;;;; access is made all the same: what follows is the unguarded build's.

(defpackage :lib (:shadow #:mem-read #:wmem-write))
(defpackage :lib.vorbis (:use :cl :core :lib) (:shadow #:wmem-read #:wmem-write #:ogg-packet))

(in-package :lib)

(export '(*guard-file* *guard-file-size* *guard-packet* *guard-packet-size* *guard-packet-room* *guard-out*
          *guard-written* guard-access))

(declaim (type u64 *guard-file* *guard-file-size* *guard-packet* *guard-packet-size* *guard-packet-room* *guard-out*
               *guard-written*)
         (type u32 *guard-hits*))
(defparameter *guard-file* 0)          ; the file in guest memory, and its bytes
(defparameter *guard-file-size* 0)
(defparameter *guard-packet* 0)        ; the packet's buffer, the bytes of the packet in it, and the buffer's
(defparameter *guard-packet-size* 0)
(defparameter *guard-packet-room* 0)
(defparameter *guard-out* 0)           ; the samples' buffer, and the bytes from its start to the last one written
(defparameter *guard-written* 0)
(defparameter *guard-hits* 0)

(defun guard-fail ()
  "count a failure: the program ends with status 1 -> 1 for the first, which the caller describes"
  (host-exit-status 1)
  (incf *guard-hits*)
  (if (= *guard-hits* 1) 1 0))

(defun guard-access (ea bytes start size what)
  "EA, after a check that its BYTES bytes are in the SIZE bytes at START; WHAT 0 the file, 1 the packet, 2 the
packet's buffer"
  (declare (type u64 ea start size) (type u32 bytes what))
  (when (or (< ea start) (> (+ (- ea start) bytes) size))
    (when (= (guard-fail) 1)
      (host-write-string "guard: ") (host-write-udec bytes)
      (host-write-string (case what (0 " bytes read at the file's byte ") (1 " bytes read at the packet's byte ")
                           (otherwise " bytes written at the packet buffer's byte ")))
      (if (< ea start)
          (progn (host-write-string "-") (host-write-udec (- start ea)))
          (host-write-udec (- ea start)))
      (host-write-string ", which has ") (host-write-udec size) (host-newline)))
  ea)

(defmacro mem-read (n ea &optional (order :be))
  `(core:mem-read ,n (guard-access ,ea ,(floor n 8) *guard-file* *guard-file-size* 0) ,order))

(defmacro wmem-write (n ea value &optional (order :le))
  `(core:wmem-write ,n (guard-access ,ea ,(floor n 8) *guard-packet* *guard-packet-room* 2) ,value ,order))

(in-package :lib.vorbis)

(defmacro wmem-read (n ea &optional (order :le))
  `(core:wmem-read ,n (guard-access ,ea ,(floor n 8) *guard-packet* *guard-packet-size* 1) ,order))

(defun guard-sample (ea bytes)
  "EA, where BYTES bytes of samples are written"
  (declare (type u64 ea) (type u32 bytes))
  (setq *guard-written* (max *guard-written* (+ (wrap 32 (- ea *guard-out*)) bytes)))   ; one before the start is huge
  ea)

(defmacro wmem-write (n ea value &optional (order :le))
  `(core:wmem-write ,n (guard-sample ,ea ,(floor n 8)) ,value ,order))

(defun ogg-packet (og dst cap)
  (declare (type ogg og) (type u64 dst) (type u32 cap))
  (setq *guard-packet* dst *guard-packet-room* cap *guard-packet-size* 0)
  (let ((n (lib:ogg-packet og dst cap)))
    (declare (type s32 n))
    (setq *guard-packet-size* (max n 0))
    n))
