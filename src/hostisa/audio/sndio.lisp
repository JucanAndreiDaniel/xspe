;;;; sndio.lisp - tools/ctil/resolute/unix/sndio.c playback commands.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The wait uses wait/poll.lisp's FreeBSD poll(2) deadline measurements.
;;;; Native write and position costs await device calibration.

(in-package :isel)

(defhostisa audio-sndio
  :row ("XSPE_AUDIO_HOST" "sndio")
  :clock :monotonic
  :resources ((track :slots 1))
  :sources ((period :kind :periodic)))

(defhostcmd audio-sndio sio-write
  :kind :issue :writes (track)
  :gives (played :source period))

(defhostcmd audio-sndio sio-revents
  :kind :poll :reads (track) :takes played)

(defhostcmd audio-sndio poll
  :kind :wait :on :kernel :fd t :takes played
  :late 1900 :p99 1190000)
