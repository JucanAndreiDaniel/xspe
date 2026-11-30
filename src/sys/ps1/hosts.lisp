;;;; hosts.lisp - the host interfaces the PS1 uses: pads, audio, the presenter's device layer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The platform already provides these to the PS3 machine (the unix
;;;; resolute's pads and audio sink, src/sys/ps3/lv2/hosts.lisp and
;;;; audio.lisp; the vulkan resolute's device layer, src/present/hosts.lisp);
;;;; a host function's C name has no package (docs/ctil.md, "Resolutes"), so
;;;; the PS1 declares the ones it calls again here, with the same signatures,
;;;; without loading the PS3's areas or the RSX presenter. The reference
;;;; bodies are those areas' references, reduced to what the PS1 needs.

(in-package :sys.ps1)

;;; ---- pads (unix: a pad script, the control mode, else SDL 3) -------------------------------

;; pad PORT: bit 32 set when connected, bits 0-15 the digital buttons in
;; the order of the PS1 pad's switch halfword, active high: 0 select, 1 L3,
;; 2 R3, 3 start, 4 up, 5 right, 6 down, 7 left, 8 L2, 9 R2, 10 L1, 11 R1,
;; 12 triangle, 13 circle, 14 cross, 15 square ([PSXSPX] "Controllers -
;; Standard Digital/Analog Controllers"). Reference: pad 0, nothing pressed.
(defhost host-pad-state ((port u32)) u64
  (if (= port 0) (ash 1 32) 0))

;;; ---- audio (unix: KIT_AUDIO_OUT raw 48 kHz stereo s16le, else SDL 3) ------------------------

(defvar *ref-audio-blocks* 0 "Reference only: blocks the host received")

;; 256 frames of CHANNELS interleaved big-endian f32 samples at guest EA,
;; scaled by LEVEL (the bits of an f32), mixed into the current period
(defhost host-audio-block ((port u32) (ea u32) (channels u32) (level u32)) nil
  (setq *ref-audio-blocks* (+ *ref-audio-blocks* 1))
  nil)

;; the period COUNTER ends: its mix is played
(defhost host-audio-period ((counter u64)) nil
  nil)

;;; ---- the presenter's device layer (resolute vulkan, present.c) -----------------------------

(defvar *ref-vkp-images* 0)

;; MODE 0 a window when there is a display, 1 a window, 2 offscreen -> 0 or < 0
(defhost host-vkp-open ((width u32) (height u32) (mode u32)) s32
  (setq *ref-vkp-images* 0)
  0)
(defhost host-vkp-close () nil nil)
;; the window's events -> 1 once it was asked to close
(defhost host-vkp-poll () s32 0)
;; a sampled image (flags 0: 2D) -> its number
(defhost host-vkp-texture ((width u32) (height u32) (depth u32) (layers u32) (levels u32) (format u32)
                           (flags u32)) u32
  (setq *ref-vkp-images* (+ *ref-vkp-images* 1))
  *ref-vkp-images*)
;; the image to its next use: 0 attachment, 1 sampled, 2 transfer source, 3 transfer destination
(defhost host-vkp-image-use ((image u32) (use u32)) nil nil)
;; the upload buffer at OFFSET (packed rows) into IMAGE
(defhost host-vkp-texture-copy ((image u32) (level u32) (layer u32) (width u32) (height u32) (depth u32)
                                (offset u32)) nil nil)
(defhost host-vkp-upload-size () u32 #x1000000)
(defhost host-vkp-put32 ((offset u32) (value u32)) nil nil)
;; the frame's command buffer, recording
(defhost host-vkp-frame-begin () u64 #xC0FFEE)
;; end the frame and show IMAGE: blitted to the window or the offscreen
;; image (KIT_PRESENT_DUMP: each offscreen frame as a PPM)
(defhost host-vkp-frame-end ((image u32)) s32 0)
;; the shown frame, offscreen, as a binary PPM
(defhost host-vkp-dump ((path string)) s32 0)
