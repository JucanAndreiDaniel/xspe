;;;; package.lisp - the DEV.BUS.SMBUS package: Intel PIIX4 / ICH SMBus host controller over dev.bus.i2c.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.bus.smbus
  (:use :cl :core :lib :dev :dev.bus.i2c :dev.bus.pci)
  (:export
    #:+smb-sts-busy+ #:+smb-sts-intr+ #:+smb-sts-dev-err+ #:+smb-sts-bus-err+
    #:+smb-sts-failed+ #:+smb-sts-alert+ #:+smb-sts-inuse+ #:+smb-sts-byte-done+
    #:+smb-cmd-quick+ #:+smb-cmd-byte+ #:+smb-cmd-byte-data+ #:+smb-cmd-word-data+
    #:+smb-cmd-proc-call+ #:+smb-cmd-block+ #:+smb-cmd-i2c-read+
    #:smbus #:make-smbus #:smbus-reset #:smbus-read #:smbus-write
    #:smbus-pci-read #:smbus-pci-write #:smbus-bus #:smbus-cfg #:smbus-io-base #:smbus-enabled-p))
