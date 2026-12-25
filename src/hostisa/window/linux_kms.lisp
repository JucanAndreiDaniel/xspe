;;;; linux_kms.lisp - the linux_kms window back end (XSPE_WINDOW_HOST=linux_kms) as a command ISA: atomic KMS on /dev/dri/card*, PRIME dma-bufs and page-flip events.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/window.md, docs/hostisa.md. window/winkms.c on kmsat.c's shared atomic KMS core [LINUX-KMS], no libdrm
;;;; and no desktop compositor. Three dumb buffers in XR24 (B G R X in memory: CTIL_WIN_PIC_BGRX) serve pictures in
;;;; memory and raw-GPU scanout (win_scanout_get); a Vulkan GPU host exports its own dma-bufs (vkdmabuf.c) and
;;;; imports them once via DRM_IOCTL_PRIME_FD_TO_HANDLE + DRM_IOCTL_MODE_ADDFB2 (win_dmabuf_import). Each show is
;;;; one non-blocking atomic commit (DRM_IOCTL_MODE_ATOMIC with DRM_MODE_ATOMIC_NONBLOCK |
;;;; DRM_MODE_PAGE_FLIP_EVENT), latching the GPU acquire sync file on the plane's IN_FENCE_FD with zero CPU wait
;;;; and zero copies past the frame's own. Flip and CRTC sequence events arrive on the DRM fd (win_native
;;;; CTIL_WIN_NATIVE_FD) with CLOCK_MONOTONIC timestamps and vblank counts. Declared, not measured: real CRTC
;;;; vblank evasion latch 500 us (unverified, as x11_xcb.lisp).

(in-package :isel)

(defhostisa linux-kms
  :row ("XSPE_WINDOW_HOST" "linux_kms")
  :clock :monotonic
  :shows-picture t
  :resources ((drm :queue) (plane :surface) (fb :slots 3))
  :sources ((vblank :kind :periodic :fd t :latch-real 500000 :latch-real-verified nil))
  :scanout (:source vblank :complete wait-flip :poll read-events :issue atomic-commit))

(defhostcmd linux-kms prime-import
  :kind :issue :operands ((fb :slot) (dmabuf :fd)) :writes (drm fb))
(defhostcmd linux-kms atomic-commit
  :kind :issue :operands ((fb :slot) (acquire-fence :fd)) :reads (fb) :writes (drm plane)
  :gives vblank :holds (fb :until flip-complete))
(defhostcmd linux-kms wait-flip
  :kind :wait :takes vblank :on :vblank :fd t)
(defhostcmd linux-kms read-events
  :kind :poll :takes vblank :fd t)
(defhostcmd linux-kms queue-vblank
  :kind :issue :writes (drm) :gives vblank)
