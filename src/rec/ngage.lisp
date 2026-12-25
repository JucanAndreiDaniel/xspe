;;;; ngage.lisp - N-Gage ARM7TDMI recompiled: code-watch check and step hook over src/rec/a32.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(define-rec-code-check :sys.ngage arm :keys ((#x100000000 2) (0 4)) :keep-marks t)

(defun sys.ngage::ngage-steps (cpu max)
  "Run up to MAX ARMv4T instructions in +code-base+ via the recompiler (else one interpreted step)."
  (declare (type arm cpu) (type u64 max))
  (unless (= sys.ngage::*code-stored* 0) (rec-code-check))
  (let ((pc (arm-pc cpu)))
    (declare (type u32 pc))
    (if (and (/= *rec-enabled* 0)
             (>= pc sys.ngage:+code-base+)
             (< pc (- (+ sys.ngage:+code-base+ #x01000000) 256)))
        (rec-run-one cpu max)
        (progn (arm-step cpu) 1))))
