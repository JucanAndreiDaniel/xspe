;;;; package.lisp - the DEV.NET.VIRTNET package: VirtIO Network Device (virtio-net, device ID 1).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.virtnet
  (:use :cl :core :lib :dev :dev.bus.virtio)
  (:export
    #:+virtnet-id+ #:+virtnet-cfg-size+
    #:+virtnet-f-csum+ #:+virtnet-f-guest-csum+ #:+virtnet-f-mtu+ #:+virtnet-f-mac+
    #:+virtnet-f-mrg-rxbuf+ #:+virtnet-f-status+ #:+virtnet-f-ctrl-vq+
    #:+virtnet-f-ctrl-rx+ #:+virtnet-f-ctrl-vlan+ #:+virtnet-f-guest-announce+
    #:+virtnet-f-mq+ #:+virtnet-f-ctrl-mac-addr+
    #:+virtnet-s-link-up+ #:+virtnet-s-announce+
    #:virtnet-setup #:virtnet-event #:virtnet-set-mac #:virtnet-set-link
    #:virtnet-receive #:virtnet-tx-hook
    #:virtnet-tx-frames #:virtnet-rx-frames #:virtnet-ctrl-cmds #:virtnet-rx-flags))
