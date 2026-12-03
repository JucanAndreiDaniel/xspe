;; The evaluator's C version of SYNTH-ENUMERATE (ctil's src/synth.c) against its Lisp definition, on the inputs
;; the synthesis makes for PPU instructions' writes, loads among them: the same candidates, in the same order,
;; both ways; at the search's bound and at a lower one, for 64 bits and for 32.
(in-package :isel)
#-ctil (defun %apply-lisp (name &rest args) (apply name args))
(x86-tiles)

(defun enum-both (spec width bound)
  "-> (same candidates) of SYNTH-ENUMERATE on SPEC's synthesis inputs, native and Lisp; nil when SPEC has no
   integer value on the samples"
  (let* ((fields (mapcar #'car *field-widths*)) (leaves (dynamic-leaves spec))
         (samples (loop for k from (1- *synth-samples*) downto 0
                        for s = (random-sample leaves fields *field-widths* nil (lambda (vs) (declare (ignore vs)) t) k)
                        when s collect s)))
    (when (and samples (not (unsampled spec fields)))
      (let* ((fn (synth-fn spec leaves fields)) (vs (mapcar (lambda (s) (sample-eval fn s)) samples)))
        (when (every #'integerp vs)
          (multiple-value-bind (vals imms) (synth-start spec samples leaves fields)
            (let* ((tiles (synth-tiles spec)) (target (mapcar (lambda (v) (ldb (byte width 0) v)) vs))
                   (c (synth-enumerate tiles vals imms samples target width bound))
                   (l (%apply-lisp 'synth-enumerate tiles vals imms samples target width bound)))
              (list (equal c l) (length c)))))))))

(let ((runs 0) (same 0) (cands 0) (*seed* 777))
  (dolist (name '(isa.ppc::cntlzw isa.ppc::mulhwu isa.ppc::adde isa.ppc::addze isa.ppc::subfe isa.ppc::extsb
                  isa.ppc::andc isa.ppc::nor isa.ppc::subf isa.ppc::neg isa.ppc::srawi isa.ppc::rlwinm
                  ;; reads from memory: tiles whose operand is an address
                  isa.ppc::lwz isa.ppc::lhz isa.ppc::lha isa.ppc::lbz isa.ppc::lwbrx isa.ppc::lwzx
                  isa.ppc::slw isa.ppc::srw isa.ppc::rlwimi isa.ppc::eqv isa.ppc::orc))
    (let* ((insn (find-insn 'isa.ppc::ppu name)) (*field-widths* (ppu-field-widths insn)))
      (with-ppu-x86
        (dolist (w (ppu-effects insn (guest-assumptions insn)))
          (let ((spec (cdr w)))
            (when (<= (term-size spec) 14)
              (dolist (case '((64 6000) (64 2500) (32 6000)))
                (let ((r (enum-both spec (first case) (second case))))
                  (when r
                    (incf runs)
                    (when (first r) (incf same))
                    (incf cands (second r)))))))))))
  (format t "~D enumerations, ~D candidates: ~D the same both ways~%" runs cands same))
