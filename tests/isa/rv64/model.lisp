;; the RISC-V model (core's defmodel, src/isa/rv64/model/<name>.lisp): its
;; extensions, and DEFRV defining an instruction only when the model has its
;; extension

(in-package :isa.rv64)

(let ((m (isa-model 'rv64)))
  (format t "model ~(~A~): features~{ ~(~A~)~}~%" m (model-features m)))
(dolist (name '(add ld mul amoadd.w fadd.d csrrw))
  (format t "~(~A~): extension ~(~A~), ~A~%" name (rv64-feature name)
          (if (model-has-all (isa-model 'rv64) (list (rv64-feature name))) "in the model" "not in the model")))
;; what DEFRV expands to for an instruction of an extension the model lacks:
;; DEFINSN gives only the name back, no instruction
(let ((*print-pretty* nil))
  (format t "~S~%" (macroexpand-1 (macroexpand-1 '(defrv mul (:asm "mul" rd rs1 rs2) (set-reg gpr rd 0))))))
