;;;; symbhw.lisp - the N-Gage's side of Symbian (src/os/symbian): its hooks on this ARM, LCD, keypad and audio.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ngage)

(defun symbian-hw-exit (reason)
  (declare (type u32 reason))
  (setq *exit-code* reason *ngage-stop* 2)
  nil)

(defun symbian-hw-ticks () (hw-tick-count))

(defun symbian-hw-wait (usec)
  (declare (type u32 usec))
  (setq *now* (+ *now* (* usec 104)))
  nil)

(defun symbian-hw-uid () +device-uid+)
(defun symbian-hw-ram-size () +sdram-size+)
(defun symbian-hw-width () +screen-w+)
(defun symbian-hw-height () +screen-h+)
(defun symbian-hw-fb () *lcd-fb-addr*)
(defun symbian-hw-fb-format () (ldb (byte 2 1) *lcd-ctrl*))

(defun symbian-hw-flush ()
  (setq *lcd-vbl* (wrap 32 (+ *lcd-vbl* 1))
        *frames* (+ *frames* 1)
        *frame-done* 1)
  (ngage-frame)
  nil)

(defun symbian-hw-keys () *keypad-state*)

(defun symbian-hw-read8 (a)
  (declare (type u32 a))
  (ng-read8 a))

(defun symbian-hw-audio-open (rate)
  (declare (type u32 rate))
  (when (> rate 0) (setq *audio-rate* rate))
  (setq *audio-ctrl* 1)
  nil)

(defun symbian-hw-audio-write (samples)
  (declare (type u32 samples))
  (setq *audio-samples* (+ *audio-samples* samples))
  nil)
