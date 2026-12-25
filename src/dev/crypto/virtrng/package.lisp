;;;; package.lisp - the DEV.CRYPTO.VIRTRNG package: VirtIO entropy source (virtio-rng, device ID 4).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.crypto.virtrng
  (:use :cl :core :lib :dev :dev.bus.virtio)
  (:export
    #:+vrng-vio-id+
    #:virtrng #:make-virtrng #:virtrng-setup #:virtrng-reset #:virtrng-event
    #:virtrng-set-seed #:virtrng-set-max-bytes #:virtrng-feed
    #:virtrng-bytes-served))
