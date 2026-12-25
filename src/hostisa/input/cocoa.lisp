;;;; cocoa.lisp - the input host XSPE_INPUT_HOST=cocoa (tools/ctil/resolute/hid/hidcoc.c): AppKit NSEvent
;;;; keyboard and mouse events forwarded from the cocoa window host (wincocoa.m).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". The read is the window's (host_win_pump drains NSApp's event queue
;;;; on the main thread); this table adds no read of its own, only the macOS virtual-keycode table lookup
;;;; and pointer state update. Costs marked estimate are not measured.

(in-package :isel)

(defhostisa input-cocoa :row ("XSPE_INPUT_HOST" "cocoa") :pump hidb-pump :events 2
  :shares-read (:window win-pump)
  :delivers ((keyboard :form :events :encoding :usage :by hidb-pump :cost (:ops 6))
             (pointer :form :events :encoding :abstract :by hidb-pump :cost (:ops 6))))

(defhostcmd input-cocoa hidb-pump :kind :poll :cost (:cpu 350 :p99 1500)) ; estimate: NSEvent dispatch + lookup
