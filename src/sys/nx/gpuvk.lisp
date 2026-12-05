;;;; gpuvk.lisp - the Switch's GPU drawn through the presenter: the 3D engine's events bound to src/present.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The 3D engine (src/isa/maxwell/draw.lisp) derives the abstract graphics
;;;; state (src/core/gfx.lisp) at each draw and clear, and calls
;;;; (MX-EVENT CH KIND). On the Switch the presenter is its consumer, so
;;;; this file defines MX-EVENT again over the presenter's entry points, as
;;;; the PS3's src/sys/ps3/present.lisp does for the RSX. There is no pair
;;;; file between the Maxwell GPU and Vulkan: the state that reaches the
;;;; presenter is the abstract one, and the presenter's own code does the
;;;; rest, as for every GPU.
;;;;
;;;;   clear    PRESENT-CLEAR of the state: the rendering to its targets (one
;;;;            image for each address, size and format; the formats are
;;;;            src/isa/maxwell/fmtgfx.lisp's DEFTEXFMTs, their Vulkan formats
;;;;            the build's plans), then vkCmdClearAttachments, or a draw of
;;;;            the rectangle for a clear of some colour channels only
;;;;   draw     not drawn: the GPU's programs are SM53 code, and their
;;;;            translation to SPIR-V is step 9. The fixed shaders of the
;;;;            presenter do not fit a draw of a programmable GPU (their vertex
;;;;            input is the placeholder's arrays 0 and 3), so the draw is
;;;;            refused: counted in *MX-VK-UNSHADED* and in the presenter's
;;;;            skipped draws (reason 0, the programs), and said once
;;;;   launch   a compute launch is not run (counted by compute.lisp)
;;;;
;;;; The guest memory behind a target is not read or written, as for the RSX
;;;; (src/present/README.md, "Images"): a target the CPU draws or reads
;;;; shows the presenter's image only. Nothing shows a target yet: the
;;;; display (vi) is step 10.

(in-package :isa.maxwell)

(declaim (type (unsigned-byte 64) *mx-vk-unshaded*))
(defparameter *mx-vk-unshaded* 0)        ; draws not drawn: no translated program (step 9)

(defun mx-vk-unshaded (p)
  "a draw with no translated program: refused, counted, said once"
  (declare (type present:present p))
  (setq *mx-vk-unshaded* (+ *mx-vk-unshaded* 1))
  (present:present-skip p 0)
  (when (mx-say-once 46)
    (say 0 "maxwell: a draw is not drawn: its programs are not translated to SPIR-V yet (counted)"))
  nil)

(defun mx-event (ch kind)
  "the 3D engine's events while the presenter is open: a clear is recorded into the frame, a draw is refused"
  (declare (type (unsigned-byte 32) ch) (type (unsigned-byte 8) kind) (ignorable ch))
  (let ((p present:*present*))
    (when (= (present:pr-open p) 1)
      (cond ((= kind +mx-event-clear+) (present:present-clear p *mx-gfx*))
            ((= kind +mx-event-draw+) (mx-vk-unshaded p)))))
  nil)
