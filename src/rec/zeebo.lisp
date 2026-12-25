;;;; zeebo.lisp - Zeebo ARM11 recompiled: code-watch check and step hook over src/rec/a32.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(declaim (type u8 *rec-zb-it-keys*))
(defparameter *rec-zb-it-keys* 0
  "1 once a block was translated inside an IT block (key carries ITSTATE): drop all blocks on code write.")

(define-rec-code-check :sys.zeebo arm :keys ((#x100000000 2) (0 4)) :unfindable *rec-zb-it-keys* :keep-marks t)

(defun sys.zeebo::zeebo-steps (cpu max)
  "Run up to MAX ARM11 instructions in RAM via the recompiler (else one interpreted step)."
  (declare (type arm cpu) (type u64 max))
  (unless (= sys.zeebo::*code-stored* 0) (rec-code-check))
  (let ((pc (arm-pc cpu)))
    (declare (type u32 pc))
    (if (and (/= *rec-enabled* 0) (< pc (- #x02000000 256)))
        (progn
          (unless (= (ash (rec-key cpu) -33) 0) (setq *rec-zb-it-keys* 1))
          (rec-run-one cpu max))
        (progn (arm-step cpu) 1))))
