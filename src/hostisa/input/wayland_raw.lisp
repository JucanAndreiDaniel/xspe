;;;; wayland_raw.lisp - the input host XSPE_INPUT_HOST=wayland_raw (tools/ctil/resolute/hid/hidwlraw.c):
;;;; raw wl_seat, wl_keyboard and wl_pointer events parsed from wayland_raw's wire socket (winwlraw.c).
;;;; The read is the window's (host_win_pump drains the Wayland socket once); this table adds no read of its
;;;; own, only the evdev-table lookup and pointer state update.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". The pump's calls as commands; :delivers what reaches the guest side
;;;; (hidsolve, src/lib/hidpath.lisp: (device :form :stream|:events|:sample :encoding :by CALL :cost (:ops N))).
;;;; Costs marked estimate are not measured.

(in-package :isel)

(defhostisa input-wayland_raw :row ("XSPE_INPUT_HOST" "wayland_raw") :pump hidb-pump :events 2
  :shares-read (:window win-pump)
  :delivers ((keyboard :form :events :encoding :linux-key :by hidb-pump :cost (:ops 6))
             (pointer :form :events :encoding :abstract :by hidb-pump :cost (:ops 6))))

(defhostcmd input-wayland_raw hidb-pump :kind :poll :fd t :cost (:cpu 300 :p99 1200)) ; estimate: parse alone
