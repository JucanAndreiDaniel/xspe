;;;; ios.lisp - iOS AArch64 EL0 recompiled: the machine's step hook over src/rec/a64.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(defun sys.ios::ios-steps (cpu max)
  "Run up to MAX AArch64 EL0 instructions via the recompiler (or one interpreted step with --interp)."
  (declare (type a64 cpu) (type u32 max))
  (when (/= *rec-stale* 0) (rec-drop-stale))
  (if (= *rec-enabled* 0)
      (progn (a64-step cpu) 1)
      (rec-run cpu 0 max)))
