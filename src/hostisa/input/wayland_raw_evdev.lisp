;;;; wayland_raw_evdev.lisp - the input host XSPE_INPUT_HOST=wayland_raw_evdev (hid/hidwlraw.c + unix/evdev.c):
;;;; focused keyboard and pointer parsed from wayland_raw's wl_seat composed at build time with kernel
;;;; /dev/input/event* gamepads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". Costs marked estimate are not measured.

(in-package :isel)

(defhostisa input-wayland_raw_evdev :row ("XSPE_INPUT_HOST" "wayland_raw_evdev") :pump hidb-pump :events 2
  :shares-read (:window win-pump) :blocking-read read-evdev-pad
  :delivers ((keyboard :form :events :encoding :linux-key :by hidb-pump :cost (:ops 6))
             (pointer :form :events :encoding :abstract :by hidb-pump :cost (:ops 6))
             (pad :form :events :encoding :linux-key-abs :by read-evdev-pad :cost (:ops 8))))

(defhostcmd input-wayland_raw_evdev read-evdev-pad :kind :poll :fd t :cost (:cpu 900 :p99 3000)) ; estimate
(defhostcmd input-wayland_raw_evdev hidb-pump :kind :poll :fd t :cost (:cpu 1200 :p99 4200)      ; estimate
  :splits ((read-evdev-pad)))
