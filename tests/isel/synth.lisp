;; CEGIS (src/isel/synth.lisp, ppcx86s.lisp): host programs found for what
;; neither the tree cover nor the e-graph tiling covers, each one proved;
;; then whole PPU variants synthesised and proved against the PPU semantics.
(in-package :isel)
(x86-tiles)

;; 1. One value: a bit of cntlzw.'s CR0, 4 when the count is above 0. The
;;    first candidates agree with it on the samples by chance (an input bit
;;    that equals bit 31 on all of them); each counterexample the prover
;;    gives becomes a sample and drops every candidate it refutes, until one
;;    is proved.
(let* ((insn (find-insn 'isa.ppc::ppu 'isa.ppc::cntlzw)) (*field-widths* (ppu-field-widths insn))
       (spec '(ash (b2i (> (sext 64 (clz 32 (:reg isa.ppc::rs))) 0)) 2)) (*print-pretty* nil))
  (with-ppu-x86
    (multiple-value-bind (cost plan)
        (synth-cover spec 64 :fields (mapcar #'car *field-widths*) :widths *field-widths*
                     :test (lambda (vs) (declare (ignore vs)) t)
                     :prove (lambda (plan)
                              (let ((host (catch 'unprovable (plan-expr plan (x86-tiles) #'x86-operand-value))))
                                (if (and (consp host) (eq (car host) :unsupported))
                                    host
                                    (prove-same `(wrap 64 ,spec) `(wrap 64 (wrap 64 ,host))
                                                :fields *field-widths* :slots *ppu-slots*)))))
      (format t "~S: cost ~D, ~D candidates proved or refuted, ~D refuted~%  ~{~S~^ ~}~%"
              spec cost (first *synth-stats*) (second *synth-stats*) (plan-ssa plan)))))

;;    An FPR is a leaf like a GPR: fneg's value, core's (fneg :f64 b) as
;;    CANON reads it (its sign bit flipped)
(let* ((insn (find-insn 'isa.ppc::ppu 'isa.ppc::fneg)) (*field-widths* (ppu-field-widths insn))
       (spec (cdr (first (ppu-effects insn (guest-assumptions insn))))) (*print-pretty* nil))
  (with-ppu-x86
    (multiple-value-bind (cost plan)
        (synth-cover spec 64 :fields (mapcar #'car *field-widths*) :widths *field-widths*
                     :test (lambda (vs) (declare (ignore vs)) t)
                     :prove (lambda (plan)
                              (prove-same `(wrap 64 ,spec) `(wrap 64 ,(plan-expr plan (x86-tiles) #'x86-operand-value))
                                          :fields *field-widths* :slots *ppu-slots*)))
      (format t "~S: cost ~D~%  ~{~S~^ ~}~%" spec cost (plan-ssa plan)))))

;; 2. Whole instructions the tree cover leaves to the interpreter: every
;;    write of each variant covered, tiled over its e-graph or synthesised,
;;    then the variant proved against the PPU semantics. The search's own
;;    tiles (x86.lisp) reach the add- and subtract-extended forms (BT puts
;;    XER.CA in CF, ADC adds it, SETB and SETO give CA and OV) and the high
;;    doublewords (MUL's and IMUL's RDX)
(print-ppu-synth '(isa.ppc::cntlzw isa.ppc::mulhwu isa.ppc::adde isa.ppc::addze isa.ppc::subfe
                   isa.ppc::mulhd isa.ppc::mulhdu))

;; 3. What has no value on the samples is not synthesised (KIT_SYNTH_TRACE
;;    says why): a test, t or nil; a quotient, which has none where the
;;    divisor is 0 (the guest tests it first); state no leaf stands for
;;    (mffs reads the FPSCR through the CPU). divw and mffs end with no
;;    variant.
(let* ((insn (find-insn 'isa.ppc::ppu 'isa.ppc::divw)) (*field-widths* (ppu-field-widths insn)))
  (with-ppu-x86
    (flet ((try (spec)
             (synth-cover spec 64 :fields (mapcar #'car *field-widths*) :widths *field-widths*
                          :test (lambda (vs) (declare (ignore vs)) t)
                          :prove (lambda (plan) (declare (ignore plan)) (list :unknown)))))
      (format t "a test as a value: ~S~%" (try '(if (= (wrap 32 (:reg isa.ppc::ra)) 0) (= (wrap 32 (:reg isa.ppc::rb)) 1) nil)))
      (format t "a quotient: ~S~%" (try '(truncate (sext 32 (:reg isa.ppc::ra)) (sext 32 (:reg isa.ppc::rb))))))))
(with-ppu-x86
  (dolist (name '(isa.ppc::divw isa.ppc::mffs))
    (format t "~(~A~): ~D variants~%" name (length (ppu-synth-variants (find-insn 'isa.ppc::ppu name))))))
