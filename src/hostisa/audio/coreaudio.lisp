;;;; coreaudio.lisp - macOS CoreAudio AudioUnit HAL output (XSPE_AUDIO_HOST=coreaudio) as a command ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/ctil/resolute/unix/coreaud.c: kAudioUnitSubType_HALOutput fed by a lock-free SPSC period ring
;;;; stored inline by the mixer (PCM_STORE, pcmput.h) [COREAUDIO]. Costs marked estimate await macOS
;;;; device calibration.

(in-package :isel)

(defhostisa audio-coreaudio
  :row ("XSPE_AUDIO_HOST" "coreaudio")
  :clock :monotonic
  :resources ((ring :slots 2))
  :sources ((period :kind :periodic)))

(defhostcmd audio-coreaudio ring-begin
  :reads (ring) :writes (ring)
  :kind :issue
  :cost (:cpu 100 :p99 400))    ; estimate: lock-free SPSC slot check

(defhostcmd audio-coreaudio ring-commit
  :reads (ring) :writes (ring)
  :kind :issue
  :gives (period-done :source period)
  :holds (ring :until period-done)
  :cost (:cpu 150 :p99 500))    ; estimate: release-store slot index

(defhostcmd audio-coreaudio ring-taken
  :reads (ring)
  :kind :poll
  :takes period-done
  :cost (:cpu 50 :p99 200))     ; estimate: atomic load of played bytes

(defhostcmd audio-coreaudio wait-mach
  :takes period-done
  :kind :wait :on :period
  :cost (:cpu 1500 :p99 25000)) ; estimate: mach_wait_until period sleep
