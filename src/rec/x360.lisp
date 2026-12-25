;;;; x360.lisp - Xbox 360 Xenon recompiled: the machine's step hook over src/rec/ppc.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(defun sys.x360::x360-steps (cpu max)
  "Run up to MAX Xenon PowerPC instructions via the recompiler (or one interpreted step with --interp)."
  (declare (type ppu cpu) (type u32 max))
  (when (/= *rec-stale* 0) (rec-drop-stale))
  (if (= *rec-enabled* 0)
      (progn (ppu-step cpu) 1)
      (rec-run-one cpu #xFFFFFFFFFFFFFFFF max)))
