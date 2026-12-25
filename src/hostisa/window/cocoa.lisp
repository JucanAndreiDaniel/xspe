;;;; cocoa.lisp - AppKit event drain and the software picture transaction [COCOA].
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; No measured costs yet. Metal command submission belongs to the GPU host.

(in-package :isel)

(defhostisa cocoa-window
  :row ("XSPE_WINDOW_HOST" "cocoa")
  :clock :monotonic
  :shows-picture t
  :resources ((picture :surface))
  :scanout (:poll drain-events :issue commit-picture))

(defhostcmd cocoa-window drain-events :kind :poll)
(defhostcmd cocoa-window commit-picture :kind :issue :reads (picture))
(defhostcmd cocoa-window latch-presented :kind :poll)
