;;;; package.lisp - the DEV.INPUT.ADB package: Apple Desktop Bus (ADB) host controller and keyboard/mouse.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.input.adb
  (:use :cl :core :lib :dev)
  (:export
    #:+adb-cmd-reset+ #:+adb-cmd-flush+ #:+adb-cmd-listen+ #:+adb-cmd-talk+
    #:+adb-addr-kbd+ #:+adb-addr-mouse+
    #:adb #:make-adb #:adb-reset #:adb-bus-reset #:adb-line
    #:adb-read #:adb-write #:adb-read-part #:adb-write-part
    #:adb-command #:adb-autopoll #:adb-srq-p
    #:adb-resp-len #:adb-resp-byte #:adb-resp-srq
    #:adb-key-event #:adb-mouse-move #:adb-mouse-button #:adb-poll-host
    #:adb-kbd-addr #:adb-kbd-handler #:adb-kbd-leds
    #:adb-mouse-addr #:adb-mouse-handler))
