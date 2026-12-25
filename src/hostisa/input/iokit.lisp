;;;; iokit.lisp - the input host XSPE_INPUT_HOST=iokit (tools/ctil/resolute/unix/iokit.c): raw macOS IOKit
;;;; HID (IOHIDManager) USB/Bluetooth gamepads and keyboards on a private CFRunLoop mode, zero SDL.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". Costs marked estimate await macOS device calibration.

(in-package :isel)

(defhostisa input-iokit :row ("XSPE_INPUT_HOST" "iokit") :pump hidb-pump :events 2 :blocking-read drain-iokit
  :delivers ((keyboard :form :events :encoding :usage :by drain-iokit :cost (:ops 8))
             (pad :form :sample :encoding :abstract :by drain-iokit :cost (:ops 14))))

(defhostcmd input-iokit drain-iokit :kind :poll :cost (:cpu 1200 :p99 4000)) ; estimate: CFRunLoopRunInMode + value cb
(defhostcmd input-iokit hidb-pump :kind :poll :cost (:cpu 1200 :p99 4000)
  :splits ((drain-iokit)))
