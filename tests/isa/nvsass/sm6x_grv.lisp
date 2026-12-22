;;;; sm6x_grv.lisp - GRV on Pascal: how grvkern.lisp's kernels compile and run on SM53's warp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun grvt-run-kernel (words params bindings &key (lanes 4) (gx 0) (prog-pc #x80000))
  "Load the bundles WORDS at PROG-PC, populate c[0] bindings+params, and execute LANES in sm53-warp-run."
  (let ((w (isa.nvsass:make-sm53-warp)))
    (core:with-isa (isa.nvsass::sm53)
      (dotimes (i (length words))
        (core:set-mem 64 (+ prog-pc (* 8 i)) (aref words i)))
      (dotimes (b (length bindings))
        (let ((va (nth b bindings)))
          (setf (isa.nvsass::cbuf 0 (* 8 b)) (core:wrap 32 va)
                (isa.nvsass::cbuf 0 (+ (* 8 b) 4)) (core:wrap 32 (ash va -32)))))
      (dotimes (p (length params))
        (setf (isa.nvsass::cbuf 0 (+ 64 (* 4 p))) (core:wrap 32 (nth p params))))
      (dotimes (lane 32)
        (let ((cpu (aref (isa.nvsass:sm53-warp-lanes w) lane)))
          (setf (aref (isa.nvsass:sm53-sv cpu) #x21) lane
                (aref (isa.nvsass:sm53-sv cpu) #x25) gx)))
      (isa.nvsass:sm53-warp-start w (- (ash 1 lanes) 1) prog-pc 0)
      (let ((steps (isa.nvsass:sm53-warp-run w 8192)))
        (unless (= (isa.nvsass:sm53-warp-exc w) 0)
          (let ((pc (isa.nvsass:sm53-warp-pc w)))
            (format t "  WARP EXC=~D at +#x~X: ~A~%" (isa.nvsass:sm53-warp-exc w) (- pc prog-pc)
                    (isa.nvsass:sm53-disassemble (core:mem 64 pc)))))
        (grvt-chk-true "warp-no-exc" (= (isa.nvsass:sm53-warp-exc w) 0))
        (grvt-chk-true "warp-finished" (< steps 8192))
        w))))

(defun grvt-mem32 (addr) (core:with-isa (isa.nvsass::sm53) (core:mem 32 addr)))
(defun grvt-set32 (addr val) (core:with-isa (isa.nvsass::sm53) (core:set-mem 32 addr val)))
(defun grvt-mem64 (addr) (core:with-isa (isa.nvsass::sm53) (core:mem 64 addr)))
(defun grvt-set64 (addr val) (core:with-isa (isa.nvsass::sm53) (core:set-mem 64 addr val)))

(defun grvt-compile () (grvsm6x-compile-words))
(defun grvt-why () *grvsm6x-why*)
(defmacro grvt-expanded () '*grvsm6x-expanded*)
(defvar *grvt-pass* "sm6x_grv: PASS (int32/int64/fp32/fp64/atom/div-gamma-theta verified)")
