;;;; audio4.lisp - tools/ctil/resolute/unix/audio4.c playback commands.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The wait uses wait/poll.lisp's FreeBSD poll(2) deadline measurements.
;;;; Native write and position costs await device calibration.

(in-package :isel)

(defhostisa audio-audio4
  :row ("XSPE_AUDIO_HOST" "audio4")
  :clock :monotonic
  :resources ((track :slots 1))
  :sources ((period :kind :periodic)))

(defhostcmd audio-audio4 write
  :kind :issue :writes (track)
  :gives (played :source period))

(defhostcmd audio-audio4 getooffs
  :kind :poll :reads (track) :takes played)

(defhostcmd audio-audio4 poll
  :kind :wait :on :kernel :fd t :takes played
  :late 1900 :p99 1190000)
