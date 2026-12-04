;;;; event.lisp - events: the readable end a service signals and a thread waits on, ClearEvent and ResetSignal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/svc/svc.c (signal_event, clear_event)
;;;; and its kernel's events ([SCARLETNX]), which port Eden's KReadableEvent
;;;; and KEvent ([EDEN]).
;;;;
;;;; An event of a service (am's messages, hid's style updates, an
;;;; operation's "done") is a slot of the table here: its signaled state and
;;;; its references. WaitSynchronization (sync.lisp) waits on it, and its
;;;; signal ends each wait that names it.
;;;;
;;;; The machine's parameters fix the table (params.lisp, +EVENT-MAX+). A
;;;; device's events (am's, hid's, nvdrv's) are the first +EV-DEVICES+
;;;; slots, each at the place params.lisp gives it: the device holds one
;;;; reference from the boot on, and never makes or frees one. The slots
;;;; after them are for the events that a request makes: the caller keeps
;;;; one reference, and each handle to the readable end (a handle of the
;;;; kind HANDLE-EVENT) keeps one; the slot is free when the last goes.
;;;;
;;;;   * (event-new signaled) an event that the caller keeps -> its slot, or
;;;;     EVENT-MAX when the table is full (params.lisp bounds them so that
;;;;     it never is)
;;;;   * (event-new-handle e) a handle to the readable end -> it, or 0
;;;;   * (event-give signaled) an event for one handle alone, which nobody
;;;;     signals (ScarletNX's new_event) -> the handle, or 0
;;;;   * (event-signal e), (event-clear e), (event-signaled-p e), (event-unref e)
;;;;
;;;; The SVCs (Switchbrew "SVC"): ClearEvent (0x12) clears the event a
;;;; handle names; ResetSignal (0x17) clears a signaled event, and answers
;;;; InvalidState for one that is not. Another handle, InvalidHandle.
;;;;
;;;; Not done yet: CreateEvent and the writable end (SignalEvent), and the
;;;; process's handle for ResetSignal.

(in-package :sys.horizon.kernel)

(defconstant event-max +event-max+)
(defconstant handle-event 2)     ; the handle kind: the readable end of event INDEX

(defmacro def-event-table ()
  `(progn
     (declaim (type (simple-array (unsigned-byte 32) (,event-max)) *ev-refs*)
              (type (simple-array (unsigned-byte 8) (,event-max)) *ev-signaled*))
     (defparameter *ev-refs* (make-array ,event-max :element-type '(unsigned-byte 32) :initial-element 0))
     (defparameter *ev-signaled* (make-array ,event-max :element-type '(unsigned-byte 8) :initial-element 0))))
(def-event-table)

(defun event-reset ()
  "each device's event kept by its device and clear, each other slot free"
  (dotimes (i event-max) (setf (aref *ev-refs* i) (if (< i +ev-devices+) 1 0) (aref *ev-signaled* i) 0))
  nil)

(defun event-new (signaled)
  "an event that the caller keeps (one reference), after the devices' -> its slot, or EVENT-MAX"
  (declare (type (unsigned-byte 32) signaled))
  (dotimes (k (- event-max +ev-devices+) event-max)
    (let ((i (+ k +ev-devices+)))
      (declare (type (unsigned-byte 32) i))
      (when (= (aref *ev-refs* i) 0)
        (setf (aref *ev-refs* i) 1 (aref *ev-signaled* i) (if (/= signaled 0) 1 0))
        (return i)))))

(defun event-unref (e)
  "one reference to event E goes: the slot is free with the last (a device's keeps the device's)"
  (declare (type (unsigned-byte 32) e))
  (when (and (< e event-max) (> (aref *ev-refs* e) (if (< e +ev-devices+) 1 0)))
    (setf (aref *ev-refs* e) (- (aref *ev-refs* e) 1))
    (when (= (aref *ev-refs* e) 0) (setf (aref *ev-signaled* e) 0)))
  nil)

(defun event-new-handle (e)
  "a handle to the readable end of event E -> the handle, or 0 when the table is full"
  (declare (type (unsigned-byte 32) e))
  (let ((h (handle-new-kind handle-event e)))
    (declare (type (unsigned-byte 32) h))
    (when (/= h 0) (setf (aref *ev-refs* e) (+ (aref *ev-refs* e) 1)))
    h))

(defun event-give (signaled)
  "an event that only the handle keeps -> the handle, or 0"
  (declare (type (unsigned-byte 32) signaled))
  (let ((e (event-new signaled)))
    (declare (type (unsigned-byte 32) e))
    (if (= e event-max)
        0
        (let ((h (event-new-handle e)))
          (event-unref e)
          h))))

(defun event-signaled-p (e)
  (declare (type (unsigned-byte 32) e))
  (= (aref *ev-signaled* e) 1))

(defun event-signal (e)
  "event E is signaled: each wait on it ends"
  (declare (type (unsigned-byte 32) e))
  (when (and (< e event-max) (= (aref *ev-signaled* e) 0))
    (setf (aref *ev-signaled* e) 1)
    (sync-wake (+ sync-event e)))
  nil)

(defun event-clear (e)
  (declare (type (unsigned-byte 32) e))
  (when (< e event-max) (setf (aref *ev-signaled* e) 0))
  nil)

;; svcClearEvent
(defsvc clear-event
  (let ((e (handle-object event-handle handle-event)))
    (if (= e handle-none)
        rc-invalid-handle
        (progn (event-clear e) rc-ok))))

;; svcResetSignal
(defsvc reset-signal
  (let ((e (handle-object handle handle-event)))
    (cond ((= e handle-none) rc-invalid-handle)
          ((not (event-signaled-p e)) rc-invalid-state)
          (t (event-clear e) rc-ok))))
