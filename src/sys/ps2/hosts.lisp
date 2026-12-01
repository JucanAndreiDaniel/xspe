;;;; hosts.lisp - the PS2 machine's host interfaces: the presenter's device layer it shows its picture through, the pad.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The build leaves src/present out (XSPE_MACHINE_PRESENTER OFF: it
;;;; presents the RSX); the machine declares the device layer's functions it
;;;; uses (tools/ctil/resolute/vulkan/present.c, as src/present/hosts.lisp
;;;; and src/sys/ps1/hosts.lisp declare them), and the pad (the unix
;;;; resolute's, as the PS3's lv2/hosts.lisp). The reference bodies record
;;;; nothing: a device with no window, pad 0 connected, nothing pressed.

(in-package :sys.ps2)

(defvar *ref-vkp-images* 0)

;; MODE 0 a window when there is a display, 1 a window, 2 offscreen -> 0 or < 0
(defhost host-vkp-open ((width u32) (height u32) (mode u32)) s32
  (setq *ref-vkp-images* 0)
  0)
(defhost host-vkp-close () nil nil)
;; a sampled image (flags 0: 2D) -> its number
(defhost host-vkp-texture ((width u32) (height u32) (depth u32) (layers u32) (levels u32) (format u32)
                           (flags u32)) u32
  (setq *ref-vkp-images* (+ *ref-vkp-images* 1))
  *ref-vkp-images*)
(defhost host-vkp-image-free ((image u32)) nil nil)
;; the image to its next use: 1 sampled
(defhost host-vkp-image-use ((image u32) (use u32)) nil nil)
;; BYTES of guest memory at EA into the upload buffer at OFFSET (SWAP 0: as they are)
(defhost host-vkp-put-guest ((offset u32) (ea u32) (bytes u32) (swap u32)) nil nil)
;; the upload buffer at OFFSET (packed rows) into IMAGE
(defhost host-vkp-texture-copy ((image u32) (level u32) (layer u32) (width u32) (height u32) (depth u32)
                                (offset u32)) nil nil)
;; the frame's command buffer, recording
(defhost host-vkp-frame-begin () u64 #xC0FFEE)
;; end the frame and show IMAGE (KIT_PRESENT_DUMP: each offscreen frame as a PPM)
(defhost host-vkp-frame-end ((image u32)) s32 0)
;; the shown frame, offscreen, as a binary PPM
(defhost host-vkp-dump ((path string)) s32 0)

;; pad PORT: bit 32 connected, bits 0-15 the CELL_PAD digital bytes (the DualShock's bit order,
;; active high); its sticks: right x, right y, left x, left y from the top byte
(defhost host-pad-state ((port u32)) u64
  (if (= port 0) (ash 1 32) 0))
(defhost host-pad-axes ((port u32)) u32
  #x80808080)
