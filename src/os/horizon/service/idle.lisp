;;;; idle.lisp - Horizon idle IPC service commands and HLE state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; UNVERIFIED: Offline/default HLE state and IPC handlers for idle promoted from service/stubs.

(in-package :os.horizon.service)

(declaim
  (type (unsigned-byte 32) *idle-auto-pd-ev*)
)

(defparameter *idle-auto-pd-ev* event-max)

(defun idle-reset ()
  "reset idle batch HLE state at boot (services-reset, hooks.lisp)"
  (setq *idle-auto-pd-ev* event-max)
  nil)

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 0 "GetAutoPowerDownEvent"
  :out-handles ((out-handle0 copy))
  ;; UNVERIFIED: persistent event handle
  (svc-give-event *idle-auto-pd-ev* out-handle0))

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 1 "IsAutoPowerDownRequested100302"
  :outs ((out-raw (bytes #x1 1)))
  (out-put out-raw 1 0) rc-ok)

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 2 "Cmd2"
  :outs ((out-raw (bytes #x1 1)))
  (out-put out-raw 1 0) rc-ok)

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 3 "SetHandlingContext"
  :args ((in-raw (bytes #x30 8)))
  rc-ok)

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 4 "LoadAndApplySettings"
  rc-ok)

(defipc-command "nn::idle::detail::IPolicyManagerSystem" 5 "ReportUserIsActive"
  rc-ok)
