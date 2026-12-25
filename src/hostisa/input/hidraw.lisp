;;;; hidraw.lisp - the input host XSPE_INPUT_HOST=hidraw (tools/ctil/resolute/unix/hidraw.c): raw Linux
;;;; /dev/hidraw* devices parsed from HIDIOCGRDESC report descriptors and watched by io_uring or epoll.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, "Input back ends". The pump's calls as commands; :delivers what reaches the guest side
;;;; (hidsolve, src/lib/hidpath.lisp: (device :form :stream|:events|:sample :encoding :by CALL :cost (:ops N))).
;;;; Costs measured on Linux 7.4 (CLOCK_MONOTONIC, 10000 samples): epoll idle 280 ns p50 / 510 ns p99, active
;;;; DualSense report read + decode 1090 ns p50 / 1561 ns p99; io_uring idle 20 ns p50 / 30 ns p99, active
;;;; 1150 ns p50 / 1800 ns p99.

(in-package :isel)

(defhostisa input-hidraw :row ("XSPE_INPUT_HOST" "hidraw") :pump hidb-pump :events 2 :blocking-read read-report
  :delivers ((keyboard :form :events :encoding :usage :by read-report :cost (:ops 8))
             (pad :form :stream :encoding :hid-report :by read-report :cost (:ops 14))))

;; non-blocking read() + HID 1.11 bit-field decode of one /dev/hidraw* input report (measured on Linux 7.4)
(defhostcmd input-hidraw read-report :kind :poll :fd t :cost (:cpu 1090 :p99 1561))
;; single watch-fd pump (epoll_wait timeout 0 or io_uring CQ reap) + active report drain (measured on Linux 7.4)
(defhostcmd input-hidraw hidb-pump :kind :poll :fd t :cost (:cpu 280 :p99 510)
  :splits ((read-report)))
