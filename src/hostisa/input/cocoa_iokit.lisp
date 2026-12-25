;;;; cocoa_iokit.lisp - the input host XSPE_INPUT_HOST=cocoa_iokit (hid/hidcoc.c + unix/iokit.c): focused
;;;; AppKit NSEvent keyboard and mouse composed at build time with raw IOKit HID USB/Bluetooth gamepads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". Costs marked estimate await macOS device calibration.

(in-package :isel)

(defhostisa input-cocoa_iokit :row ("XSPE_INPUT_HOST" "cocoa_iokit") :pump hidb-pump :events 2
  :shares-read (:window win-pump) :blocking-read drain-iokit-pad
  :delivers ((keyboard :form :events :encoding :usage :by hidb-pump :cost (:ops 6))
             (pointer :form :events :encoding :abstract :by hidb-pump :cost (:ops 6))
             (pad :form :sample :encoding :abstract :by drain-iokit-pad :cost (:ops 14))))

(defhostcmd input-cocoa_iokit drain-iokit-pad :kind :poll :cost (:cpu 1200 :p99 4000)) ; estimate: CFRunLoopRunInMode
(defhostcmd input-cocoa_iokit hidb-pump :kind :poll :cost (:cpu 1550 :p99 5500)        ; estimate: Cocoa + IOKit drain
  :splits ((drain-iokit-pad)))
