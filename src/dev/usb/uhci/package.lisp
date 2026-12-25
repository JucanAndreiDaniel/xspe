;;;; package.lisp - the DEV.USB.UHCI package: Intel Universal Host Controller Interface (UHCI USB 1.1).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.usb.uhci
  (:use :cl :core :lib :dev :dev.usb.core)
  (:export
    #:+uhci-never+ #:+uhci-frame-bits+
    #:uhci #:make-uhci #:uhci-reset #:uhci-line
    #:uhci-set-memory #:uhci-set-wide-memory
    #:uhci-attach-hid-kbd #:uhci-attach-dev #:uhci-kbd #:uhci-device
    #:uhci-read #:uhci-write #:uhci-read-part #:uhci-write-part
    #:uhci-advance #:uhci-to-event #:uhci-frame-step))
