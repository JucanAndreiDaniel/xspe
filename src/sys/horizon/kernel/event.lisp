;;;; event.lisp - events: the readable end a service signals and a thread waits on, ClearEvent and ResetSignal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/svc/svc.c (signal_event, clear_event)
;;;; and its kernel's events ([SCARLETNX]), which port Eden's KReadableEvent
;;;; and KEvent ([EDEN]).
;;;;
;;;; An event of a service (am's messages, hid's style updates, an
;;;; operation's "done") is a slot of the table here: its signaled state and
;;;; its references. The service that keeps it holds one reference, and each
;;;; handle to its readable end (a handle of the kind HANDLE-EVENT) holds one;
;;;; the slot is free when the last goes. A service signals and clears it;
;;;; WaitSynchronization (sync.lisp) waits on it, and its signal ends each
;;;; wait that names it.
;;;;
;;;;   * (event-new signaled) an event that the caller keeps -> its slot, or
;;;;     EVENT-MAX when the table is full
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

(defconstant event-max 64)
(defconstant handle-event 2)     ; the handle kind: the readable end of event INDEX

(declaim (type (simple-array (unsigned-byte 32) (64)) *ev-refs*)
         (type (simple-array (unsigned-byte 8) (64)) *ev-signaled*))
(defparameter *ev-refs* (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ev-signaled* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))

(defun event-reset ()
  (dotimes (i event-max) (setf (aref *ev-refs* i) 0 (aref *ev-signaled* i) 0))
  nil)

(defun event-new (signaled)
  "an event that the caller keeps (one reference) -> its slot, or EVENT-MAX"
  (declare (type (unsigned-byte 32) signaled))
  (dotimes (i event-max event-max)
    (when (= (aref *ev-refs* i) 0)
      (setf (aref *ev-refs* i) 1 (aref *ev-signaled* i) (if (/= signaled 0) 1 0))
      (return i))))

(defun event-unref (e)
  "one reference to event E goes: the slot is free with the last"
  (declare (type (unsigned-byte 32) e))
  (when (and (< e event-max) (> (aref *ev-refs* e) 0))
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
    (if (= e handle-max)
        rc-invalid-handle
        (progn (event-clear e) rc-ok))))

;; svcResetSignal
(defsvc reset-signal
  (let ((e (handle-object handle handle-event)))
    (cond ((= e handle-max) rc-invalid-handle)
          ((not (event-signaled-p e)) rc-invalid-state)
          (t (event-clear e) rc-ok))))
