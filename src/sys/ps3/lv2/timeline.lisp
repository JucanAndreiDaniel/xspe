;;;; timeline.lisp - a line per flip: when it came, what the frame cost and who spent it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The kit's --flip-log turns it on. Each flip (seen after the platform's
;;;; turn in sched-run, which runs the RSX) prints
;;;;   flip N wall_us W virtual_us V draws D clears C transfers T blits B ppu_us P spu_us S plat_us R
;;;; W the host's microseconds since the log began, V the virtual clock, the
;;;; RSX's counts since the previous flip, and the host's microseconds since
;;;; then in PPU slices, SPU runs and the platform's turns (the RSX and the
;;;; presenter, which shows the frame inside the turn that flips).

(in-package :sys.ps3.lv2)

(declaim (type (unsigned-byte 64) *time-ppu* *time-spu* *time-plat* *time-t0*)
         (type (unsigned-byte 32) *time-log* *time-flips* *time-draws* *time-clears* *time-transfers* *time-blits*))
(defparameter *time-log* 0)             ; 1: --flip-log
(defparameter *time-ppu* 0)
(defparameter *time-spu* 0)
(defparameter *time-plat* 0)
(defparameter *time-t0* 0)              ; the host's microseconds when the log began
(defparameter *time-flips* 0)           ; the RSX's counts at the last line
(defparameter *time-draws* 0)
(defparameter *time-clears* 0)
(defparameter *time-transfers* 0)
(defparameter *time-blits* 0)

;; the host's microseconds: none here; the kit (src/sys/ps3/main.lisp)
;; defines it again over the platform's clock
(declaim (notinline sched-usec))
(defun sched-usec () 0)

(defun time-mark ()
  "the host's microseconds when the log is on, else 0 (time-add then adds nothing)"
  (if (= *time-log* 0) 0 (sched-usec)))

(defun time-start (rsx)
  "begin the log: the clock and the RSX's counts as they are now"
  (declare (type rsx rsx))
  (setq *time-log* 1 *time-t0* (sched-usec) *time-ppu* 0 *time-spu* 0 *time-plat* 0
        *time-flips* (rsx-flips rsx) *time-draws* (rsx-draws rsx) *time-clears* (rsx-clears rsx)
        *time-transfers* (rsx-transfers rsx) *time-blits* (rsx-blits rsx)))

(defun time-flip-line (rsx now virtual)
  "the line of the flips since the last one, at host microseconds NOW and virtual time VIRTUAL"
  (declare (type rsx rsx) (type (unsigned-byte 64) now virtual))
  (host-write-string "flip ")
  (host-write-udec (rsx-flips rsx))
  (host-write-string " wall_us ")
  (host-write-udec (wrap 64 (- now *time-t0*)))
  (host-write-string " virtual_us ")
  (host-write-udec virtual)
  (host-write-string " draws ")
  (host-write-udec (wrap 32 (- (rsx-draws rsx) *time-draws*)))
  (host-write-string " clears ")
  (host-write-udec (wrap 32 (- (rsx-clears rsx) *time-clears*)))
  (host-write-string " transfers ")
  (host-write-udec (wrap 32 (- (rsx-transfers rsx) *time-transfers*)))
  (host-write-string " blits ")
  (host-write-udec (wrap 32 (- (rsx-blits rsx) *time-blits*)))
  (host-write-string " ppu_us ")
  (host-write-udec *time-ppu*)
  (host-write-string " spu_us ")
  (host-write-udec *time-spu*)
  (host-write-string " plat_us ")
  (host-write-udec *time-plat*)
  (host-newline)
  (setq *time-ppu* 0 *time-spu* 0 *time-plat* 0
        *time-flips* (rsx-flips rsx) *time-draws* (rsx-draws rsx) *time-clears* (rsx-clears rsx)
        *time-transfers* (rsx-transfers rsx) *time-blits* (rsx-blits rsx)))
