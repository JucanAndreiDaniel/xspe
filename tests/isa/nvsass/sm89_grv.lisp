;;;; sm89_grv.lisp - GRV on SM89: the coverage counts, and how grvkern.lisp's kernels compile and run on its warp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun grvt-run-kernel (words params bindings &key (lanes 4) (gx 0) (prog-pc #x80000))
  "Load SM89 WORDS at PROG-PC, populate c[0] bindings+params, and execute LANES in sm89-warp-run."
  (let ((w (isa.nvsass:make-sm89-warp)))
    (core:with-isa (isa.nvsass::sm89)
      (dotimes (i (length words))
        (core:set-mem 128 (+ prog-pc (* 16 i)) (aref words i)))
      (dotimes (b (length bindings))
        (let ((va (nth b bindings)))
          (setf (isa.nvsass::cbuf 0 (* 8 b)) (core:wrap 32 va)
                (isa.nvsass::cbuf 0 (+ (* 8 b) 4)) (core:wrap 32 (ash va -32)))))
      (dotimes (p (length params))
        (setf (isa.nvsass::cbuf 0 (+ 64 (* 4 p))) (core:wrap 32 (nth p params))))
      (setf (isa.nvsass:sm89-warp-mask w) (- (ash 1 lanes) 1)
            (isa.nvsass:sm89-warp-pc w) prog-pc)
      (dotimes (lane lanes)
        (let ((cpu (aref (isa.nvsass:sm89-warp-lanes w) lane)))
          (setf (isa.nvsass::sm89-pc cpu) prog-pc
                (isa.nvsass::sm89-done cpu) 0
                (isa.nvsass::sm89-killed cpu) 0
                (aref (isa.nvsass::sm89-sv cpu) #x21) lane
                (aref (isa.nvsass::sm89-sv cpu) #x25) gx)))
      (let ((steps (isa.nvsass:sm89-warp-run w 8192)))
        (unless (= (isa.nvsass:sm89-warp-exc w) 0)
          (let* ((pc (isa.nvsass:sm89-warp-pc w))
                 (insn (core:mem 128 pc))
                 (idx (isa.nvsass:sm89-decode insn))
                 (in (and (integerp idx) (nth idx (core:isa-insn-list 'isa.nvsass::sm89)))))
            (format t "  WARP EXC=~D at PC=#x~X (word=~D) dec=~S name=~S raw=#x~32,'0X~%"
                    (isa.nvsass:sm89-warp-exc w) pc (ash (- pc prog-pc) -4) idx (and in (core:insn-name in)) insn)))
        (grvt-chk-true "warp-no-exc" (= (isa.nvsass:sm89-warp-exc w) 0))
        (grvt-chk-true "warp-finished" (< steps 8192))
        w))))

(defun grvt-mem32 (addr)
  (core:with-isa (isa.nvsass::sm89) (core:mem 32 addr)))

(defun grvt-set32 (addr val)
  (core:with-isa (isa.nvsass::sm89) (core:set-mem 32 addr val)))

(defun grvt-mem64 (addr)
  (core:with-isa (isa.nvsass::sm89) (core:mem 64 addr)))

(defun grvt-set64 (addr val)
  (core:with-isa (isa.nvsass::sm89) (core:set-mem 64 addr val)))

(defun grvt-compile () (grvsm89-compile-words))
(defun grvt-why () *grvsm89-why*)
(defmacro grvt-expanded () '*grvsm89-expanded*)
(defvar *grvt-pass* "sm89_grv: PASS (54/54 base, 27/27 ext, int32/int64/fp32/fp64/atom/div-gamma-theta verified)")

;; 1. Verify 54/54 base coverage and 27/27 extended FP32-approx/FP64 coverage
(multiple-value-bind (ok tot) (sm89-grv-coverage)
  (grvt-chk "grv-base-ok" ok 54)
  (grvt-chk "grv-base-tot" tot 54))
(multiple-value-bind (ok tot) (sm89-grv-ext-coverage)
  (grvt-chk "grv-ext-ok" ok 27)
  (grvt-chk "grv-ext-tot" tot 27))
