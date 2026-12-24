;;;; brewhw.lisp - the Zeebo's side of BREW (src/os/brew): its hooks on this ARM, display, audio and GPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.zeebo)

(defun brew-hw-write32 (a v)
  (declare (type u32 a v))
  (zb-write32 a v)
  nil)

(defun brew-hw-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (zb-write16 a v)
  nil)

(defun brew-hw-fb () *mdp-fb-addr*)
(defun brew-hw-width () *mdp-w*)
(defun brew-hw-height () *mdp-h*)
(defun brew-hw-stride () *mdp-stride*)
(defun brew-hw-ram-size () +ram-size+)
(defun brew-hw-clock-usec () (zeebo-clock-usec))

(defun brew-hw-exit (code)
  (declare (type u32 code))
  (setq *exit-code* code *zeebo-stop* 2)
  nil)

(defun brew-hw-present ()
  (setq *frames* (+ *frames* 1) *vblanks* (+ *vblanks* 1)
        *vic-status* (logior *vic-status* 1))
  (zeebo-present-frame)
  nil)

(defun brew-hw-frames () (wrap 32 *frames*))

(defun brew-hw-audio-write (samples)
  (declare (type u32 samples))
  (setq *audio-samples* (wrap 32 (+ *audio-samples* samples)))
  *audio-samples*)

(defun brew-hw-clear-rgb565 () *gles-clear-rgb565*)

(defun brew-hw-set-clear-rgb565 (colour)
  (declare (type u32 colour))
  (setq *gles-clear-rgb565* colour)
  nil)

(defun brew-hw-drew ()
  (setq *gles-draws* (+ *gles-draws* 1))
  nil)
