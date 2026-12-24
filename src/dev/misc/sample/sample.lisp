;;;; sample.lisp - sample board glue: a selector, its data and an ID.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows a register kept in an array element (:place), :when, and a :ro constant.

(in-package :dev.misc.sample)

(defconstant +rf-bad-sel+ 0)

(defstruct (sample-misc (:include dev))
  (sel 0 :type u32)
  (slots (make-array 16 :element-type 'u32 :initial-element 0) :type (simple-array u32 (16))))

(defun bad-selector (d)
  (declare (type sample-misc d))
  (dev-refuse d +rf-bad-sel+ "sample-misc: selector " (hex (sample-misc-sel d) 8) " out of range")
  nil)

(defdevice sample-misc :size #x1000 :lanes t :state (sample-misc d :declared t)
  :rest (dev-read d off)
  :rest-write ((dev-store d off v mask)))

(defdevreg sample-misc sel  #x00)
(defdevreg sample-misc data #x04 :when (< (sample-misc-sel d) 16)
  :place (aref (sample-misc-slots d) (sample-misc-sel d)))
(defdevreg sample-misc data-none #x04 :keep 0 :read (progn (bad-selector d) 0) :read-acts t
  :write ((bad-selector d)))
(defdevreg sample-misc id   #x08 :access :ro :read #x58535045)            ; "XSPE"

(define-device-access sample-misc)

(defun sample-misc-reset (d)
  (declare (type sample-misc d))
  (dev-reset d)
  (sample-misc-registers-reset d)
  (dotimes (i 16) (setf (aref (sample-misc-slots d) i) 0))
  nil)
