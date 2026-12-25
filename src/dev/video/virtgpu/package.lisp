;;;; package.lisp - the DEV.VIDEO.VIRTGPU package: VirtIO GPU 2D device (virtio-gpu, device ID 16).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.video.virtgpu
  (:use :cl :core :lib :dev :dev.bus.virtio :dev.video.fb)
  (:export
    #:+vgpu-cmd-get-display-info+ #:+vgpu-cmd-res-create-2d+ #:+vgpu-cmd-res-unref+
    #:+vgpu-cmd-set-scanout+ #:+vgpu-cmd-res-flush+ #:+vgpu-cmd-xfer-to-host-2d+
    #:+vgpu-cmd-res-attach-backing+ #:+vgpu-cmd-res-detach-backing+ #:+vgpu-cmd-get-edid+
    #:+vgpu-cmd-update-cursor+ #:+vgpu-cmd-move-cursor+
    #:+vgpu-resp-ok-nodata+ #:+vgpu-resp-ok-display-info+ #:+vgpu-resp-ok-edid+
    #:+vgpu-resp-err-unspec+ #:+vgpu-resp-err-oom+ #:+vgpu-resp-err-bad-scanout+
    #:+vgpu-resp-err-bad-res+ #:+vgpu-resp-err-bad-param+
    #:+vgpu-fmt-b8g8r8a8+ #:+vgpu-fmt-b8g8r8x8+ #:+vgpu-fmt-a8r8g8b8+
    #:+vgpu-fmt-x8r8g8b8+ #:+vgpu-fmt-r8g8b8a8+ #:+vgpu-fmt-x8b8g8r8+
    #:+vgpu-fmt-a8b8g8r8+ #:+vgpu-fmt-r8g8b8x8+
    #:virtgpu #:make-virtgpu #:virtgpu-setup #:virtgpu-reset #:virtgpu-event
    #:virtgpu-set-display #:virtgpu-raise-display-event
    #:virtgpu-fb #:virtgpu-flushes #:virtgpu-transfers
    #:virtgpu-cursor-x #:virtgpu-cursor-y #:virtgpu-cursor-res))
