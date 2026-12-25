;;;; profiler.lisp - Horizon profiler IPC service commands and HLE state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; UNVERIFIED: Offline/default HLE state and IPC handlers for profiler promoted from service/stubs.

(in-package :os.horizon.service)

(declaim
  (type (unsigned-byte 32) *profiler-sys-ev*))

(defparameter *profiler-sys-ev* event-max)

(defun profiler-reset ()
  "reset profiler HLE state at boot (services-reset, hooks.lisp)"
  (setq *profiler-sys-ev* event-max)
  nil)

(defipc-command "nn::profiler::IProfiler" 0 "GetSystemEvent"
  :out-handles ((out-handle0 copy))
  ;; UNVERIFIED: persistent event handle
  (svc-give-event *profiler-sys-ev* out-handle0))

(defipc-command "nn::profiler::IProfiler" 1 "StartSignalingEvent"
  rc-ok)

(defipc-command "nn::profiler::IProfiler" 2 "StopSignalingEvent"
  rc-ok)
