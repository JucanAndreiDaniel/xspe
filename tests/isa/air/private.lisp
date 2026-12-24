;;;; private.lisp - the AIR builder's private variable: alloca, store, load (air_private).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.air)

(let* ((sh (make-air-shader))
       (n 0))
  (ais-begin-compute sh)
  (let* ((p (ais-alloca sh +aty-i32+ +aty-ptr-i32-priv+ 4))
         (v (ais-const-i32 sh 7)))
    (ais-store sh p v 4)
    (ais-load sh +aty-i32+ p 4)
    (ais-ret sh 0))
  (setf n (ais-finish sh))
  (format t "air private: module ~D bytes, failed ~D~%" n (ais-failed sh))
  (when (or (= n 0) (/= (ais-failed sh) 0))
    (error "air private: the module did not finish")))

;; an operation's code by its name, LLVM's own numbers ([LLVMBC]): a float operation has the integer one's
(loop for (op code class) in '(("add" 0 :binop) ("fadd" 0 :fop) ("fsub" 1 :fop) ("fmul" 2 :fop) ("fdiv" 4 :fop)
                               ("icmp.eq" 32 :icmp) ("fcmp.oeq" 1 :fcmp) ("bitcast" 11 :cast) ("fneg" 0 :unop))
      do (multiple-value-bind (c k) (air-op-code op)
           (format t "~A: ~A ~A~%" op c k)
           (unless (and (eql c code) (eq k class))
             (error "air private: ~A is ~A ~A, not ~A ~A" op c k code class))))
(when (air-op-code "air.fma.f32") (error "air private: a call has no instruction code"))
