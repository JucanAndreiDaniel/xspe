;; An instruction isel covers whose plans the register map cannot hold is
;; left to the interpreter: where the emitters are generated a line must say
;; so, with what the plans need and what the map gives (src/rec/gen.lisp's
;; rec-unfit-line). The map here has one XMM temporary (unfitm.lisp).
(in-package :rec)

(defun op-node (op &rest children)
  (let ((tile (or (isel::x86-tile-of op) (error "no x86 tile ~S" op))))
    (list* :op op (getf tile :rkind) (getf tile :okinds) children)))

(let* ((insn (find-insn 'isa.spu::spu 'isa.spu::a))
       ;; (ra + rb) & (ra - rb): two XMM values held at once, then a third for neither
       (wide (list 0 nil
                   (list (cons '(:gpr isa.spu::rt)
                               (op-node 'isa.x86::pand.xmm.xmm/m128
                                        (op-node 'isa.x86::paddd.xmm.xmm/m128
                                                 '(:leaf (:reg isa.spu::ra)) '(:leaf (:reg isa.spu::rb)))
                                        (op-node 'isa.x86::psubd.xmm.xmm/m128
                                                 '(:leaf (:reg isa.spu::rb)) '(:leaf (:reg isa.spu::ra))))))
                   nil))
       ;; rt = ra: one XMM value
       (narrow (list 0 nil (list (cons '(:gpr isa.spu::rt) '(:leaf (:reg isa.spu::ra)))) nil)))
  (format t "the map's scratch XMM: ~D~%" +rec-nvscratch+)
  (format t "a plan too wide: ~A~%" (rec-unfit-line insn (list wide)))
  (format t "a plan that fits: ~A~%" (rec-unfit-line insn (list narrow)))
  (format t "a wide and a fitting variant: ~A~%" (rec-unfit-line insn (list wide narrow)))
  (format t "no variant (isel does not cover it): ~A~%" (rec-unfit-line insn nil))
  (format t "said where the emitters are generated, and the instruction left out: ~A~%"
          (rec-say-unfit insn (list wide))))
