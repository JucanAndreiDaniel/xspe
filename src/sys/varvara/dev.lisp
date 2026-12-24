;;;; dev.lisp - Varvara's device page: each DEI and DEO port to its device.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Uxn's device calls (src/isa/uxn/state.lisp UXN-DEVICE-IN and
;;;; UXN-DEVICE-OUT), defined again for the machine. A port with no effect
;;;; reads and keeps its byte on the page, as [UXN11]'s emu_dei and emu_deo.
;;;; The Audio devices (#x30-#x6f) are not described yet: a note (a DEO of a
;;;; pitch port) is counted and said once, their output port reads 0, and
;;;; their vectors never run (README.md).

(in-package :sys.varvara)

(declaim (type u8 *said-audio*))
(defparameter *said-audio* 0)

;;; the device page: a DEI with no line reads the byte on it, a DEO with none is the byte alone
(defdevice varvara :size #x100 :width 8 :state (uxn cpu :declared t) :rest (uxn-dev8 off))
(defdevreg varvara expansion #x03 :access :wo :keep 0 :write ((system-expansion)))
(defdevreg varvara wsp       #x04 :keep 0 :read (uxn-wsp cpu) :write ((setf (uxn-wsp cpu) (uxn-dev8 #x04))))
(defdevreg varvara rsp       #x05 :keep 0 :read (uxn-rsp cpu) :write ((setf (uxn-rsp cpu) (uxn-dev8 #x05))))
;; the low byte of each of the red, green and blue shorts
(defdevreg varvara colour    (#x09 :count 3 :stride 2) :access :wo :keep 0 :write ((screen-colorize)))
(defdevreg varvara debug     #x0E :access :wo :keep 0 :write ((system-debug)))
(defdevreg varvara console   (#x10 :count 16) :access :wo :keep 0 :write ((console-out (+ #x10 i))))
(defdevreg varvara screen    (#x20 :count 8) :access :wo :keep 0 :write ((screen-out (+ #x20 i))))
(defdevreg varvara screen-xya (#x28 :count 6) :keep 0 :read-acts t :read (screen-in (+ #x28 i))
  :write ((screen-out (+ #x28 i))))
(defdevreg varvara screen-act (#x2E :count 2) :access :wo :keep 0 :write ((screen-out (+ #x2e i))))
;; the Audio devices, #x30 to #x6F: the output port reads 0, a DEO of a pitch port is a note
(defdevreg varvara audio-out (#x34 :count 4 :stride 16) :access :ro :read 0)
(defdevreg varvara audio-pitch (#x3F :count 4 :stride 16) :access :wo :keep 0
  :write ((setq *audio-notes* (+ *audio-notes* 1))
          (when (= *said-audio* 0)
            (setq *said-audio* 1)
            (say 0 "varvara: the Audio devices are not described yet: their notes are counted, not played"))))
(defdevreg varvara file      (#xA0 :count #x20) :access :wo :keep 0 :write ((file-out (+ #xa0 i))))
(defdevreg varvara datetime  (#xC0 :count 11) :access :ro :read-acts t :moves t :read (datetime-in (+ #xc0 i)))
(define-device-access varvara)

(defun uxn-device-in (cpu port)
  (declare (type uxn cpu) (type u8 port))
  (the u8 (varvara-read cpu port)))

(defun uxn-device-out (cpu port)
  (declare (type uxn cpu) (type u8 port))
  (varvara-write cpu port 0)
  nil)
