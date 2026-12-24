;;;; sample.lisp - sample bridge: its own two registers and two windows that software places.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows DEFBUSMAP: a line a thing, :value for a register kept in a place, :write :ignored for one that only the bridge
;;;; writes, :window for a range that a register moves, and :default for what no line has. A machine that has a map loads XSPE_CORE_BUSMAP before it.

(in-package :dev.bus.sample)

(defconstant +rf-unmapped+ 0)
(defconstant +rf-bad-slot+ 1)

(defstruct (sample-bridge (:include dev))
  (ctrl 0 :type u32)
  (last-miss 0 :type u32)
  (base (make-array 2 :element-type 'u32 :initial-element 0) :type (simple-array u32 (2)))
  (bytes (make-array 2 :element-type 'u32 :initial-element 0) :type (simple-array u32 (2)))   ; 0: nothing there
  (slot0 (make-dev) :type dev)
  (slot1 (make-dev) :type dev))

(declaim (type sample-bridge *bridge*))
(defparameter *bridge* (make-sample-bridge))

(defun sample-bus-reset ()
  (dev-reset *bridge*)
  (dev-reset (sample-bridge-slot0 *bridge*))
  (dev-reset (sample-bridge-slot1 *bridge*))
  (setf (sample-bridge-ctrl *bridge*) 0 (sample-bridge-last-miss *bridge*) 0)
  (dotimes (i 2)
    (setf (aref (sample-bridge-base *bridge*) i) 0 (aref (sample-bridge-bytes *bridge*) i) 0))
  nil)

(defun sample-bus-attach (slot base bytes)
  "Place the window of SLOT, 0 or 1: BYTES from BASE."
  (declare (type u32 slot base bytes))
  (if (< slot 2)
      (setf (aref (sample-bridge-base *bridge*) slot) base
            (aref (sample-bridge-bytes *bridge*) slot) bytes)
      (dev-refuse *bridge* +rf-bad-slot+ "sample-bus: slot " (udec slot) " is neither 0 nor 1; no window is placed"))
  nil)

(defun bridge-miss (a)
  (declare (type u32 a))
  (setf (sample-bridge-last-miss *bridge*) a)
  (dev-refuse *bridge* +rf-unmapped+ "sample-bus: nothing at " (hex a 8))
  #xFFFFFFFF)

(defbusmap sample-bus (:bits 32 :sizes (32) :order :le :lanes t :aligned :own
                       :default (:read (bridge-miss a) :write (bridge-miss a)))
  (ctrl      #x0 4 :value (sample-bridge-ctrl *bridge*))
  (last-miss #x4 4 :value (sample-bridge-last-miss *bridge*) :write :ignored)
  (slot0     0 #x100000000
             :window ((aref (sample-bridge-base *bridge*) 0) (aref (sample-bridge-bytes *bridge*) 0))
             :read (dev-read (sample-bridge-slot0 *bridge*) off)
             :write (dev-store (sample-bridge-slot0 *bridge*) off v mask))
  (slot1     0 #x100000000
             :window ((aref (sample-bridge-base *bridge*) 1) (aref (sample-bridge-bytes *bridge*) 1))
             :read (dev-read (sample-bridge-slot1 *bridge*) off)
             :write (dev-store (sample-bridge-slot1 *bridge*) off v mask)))
