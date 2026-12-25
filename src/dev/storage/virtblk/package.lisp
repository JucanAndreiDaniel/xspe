;;;; package.lisp - the DEV.STORAGE.VIRTBLK package: VirtIO block device (virtio-blk, device ID 2).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.storage.virtblk
  (:use :cl :core :lib :dev :dev.bus.virtio :dev.storage.blk)
  (:export
    #:+vblk-t-in+ #:+vblk-t-out+ #:+vblk-t-flush+ #:+vblk-t-get-id+
    #:+vblk-t-discard+ #:+vblk-t-write-zeroes+
    #:+vblk-s-ok+ #:+vblk-s-ioerr+ #:+vblk-s-unsupp+
    #:+vblk-vio-id+ #:+vblk-vio-cfg-size+
    #:+vblk-vio-f-size-max+ #:+vblk-vio-f-seg-max+ #:+vblk-vio-f-geometry+
    #:+vblk-vio-f-ro+ #:+vblk-vio-f-blk-size+ #:+vblk-vio-f-flush+
    #:+vblk-vio-f-topology+ #:+vblk-vio-f-config-wce+ #:+vblk-vio-f-mq+
    #:+vblk-vio-f-discard+ #:+vblk-vio-f-write-zeroes+
    #:virtblk #:make-virtblk #:virtblk-setup #:virtblk-reset #:virtblk-event
    #:virtblk-attach #:virtblk-set-ro #:virtblk-set-id #:virtblk-set-geometry))
