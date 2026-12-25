;;;; package.lisp - the DEV.NET.BT package: a Bluetooth controller on an HCI UART transport (H4), and the chips that derive from it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.bt
  (:use :cl :core :lib :dev :dev.io.serial)
  (:export
    #:bt-hci #:make-bt-hci #:bt-attach #:bt-service #:bt-tick #:bt-hold #:bt-held #:bt-inq-left
    #:bt-kind #:bt-bdaddr #:bt-baud #:bt-patch-bytes #:bt-patched #:bt-commands #:bt-unknown #:bt-scan
    #:+bt-generic+ #:+bcm4356a3+))
