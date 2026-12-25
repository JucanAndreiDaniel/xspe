;;;; wayland_raw_hidraw.lisp - the input host XSPE_INPUT_HOST=wayland_raw_hidraw (hid/hidwlraw.c + unix/hidraw.c):
;;;; focused keyboard and pointer parsed from wayland_raw's wl_seat composed at build time with raw Linux
;;;; /dev/hidraw* gamepads watched by io_uring or epoll.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". Hidraw poll costs measured on Linux 7.4 (CLOCK_MONOTONIC, 10000 samples):
;;;; epoll idle 280 ns p50 / 510 ns p99, active DualSense report 1090 ns p50 / 1561 ns p99; io_uring idle
;;;; 20 ns p50 / 30 ns p99.

(in-package :isel)

(defhostisa input-wayland_raw_hidraw :row ("XSPE_INPUT_HOST" "wayland_raw_hidraw") :pump hidb-pump :events 2
  :shares-read (:window win-pump) :blocking-read read-hidraw-pad
  :delivers ((keyboard :form :events :encoding :linux-key :by hidb-pump :cost (:ops 6))
             (pointer :form :events :encoding :abstract :by hidb-pump :cost (:ops 6))
             (pad :form :stream :encoding :hid-report :by read-hidraw-pad :cost (:ops 14))))

;; non-blocking read() + HID 1.11 bit-field decode of one /dev/hidraw* pad report (measured on Linux 7.4)
(defhostcmd input-wayland_raw_hidraw read-hidraw-pad :kind :poll :fd t :cost (:cpu 1090 :p99 1561))
;; window parse (300 ns estimate) + hidraw epoll/io_uring watch poll (280 ns epoll / 20 ns io_uring measured)
(defhostcmd input-wayland_raw_hidraw hidb-pump :kind :poll :fd t :cost (:cpu 580 :p99 1710)
  :splits ((read-hidraw-pad)))
