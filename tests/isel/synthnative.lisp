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

;; Two cases built here, with prices of their own, for what the instructions' writes do not give:
;; 1. a level-2 candidate exactly one cost unit dearer than one found at level 1: at the bound, so never a
;;    candidate (x + 2 by ADD2 at 9; INC of x + 1 at 5 + 5);
;; 2. a target only a level-2 combination with two constants loaded into registers reaches (x + 1 + 3 * 7):
;;    never tried, so nothing is found.
(defun constructed (tiles prices imms target-of)
  "-> (costs found, the same both ways)"
  (let* ((xs '(12345 987654321 77 3141592653589793))
         (samples (mapcar (lambda (x) (declare (ignore x)) (make-sample :leaves nil :fields nil :mem (cons 0 nil))) xs))
         (vals (list (make-val :cost 0 :plan '(:leaf (:reg isa.ppc::ra)) :sig xs)))
         (target (mapcar (lambda (x) (ldb (byte 64 0) (funcall target-of x))) xs))
         (*tile-cost* (lambda (op kind) (declare (ignore kind)) (getf prices op)))
         (*leaf-cost* (lambda (term kind) (declare (ignore term kind)) 1))
         (*leaf-p* (lambda (term kind ctx) (declare (ignore term ctx)) (eq kind :i64)))
         (c (synth-enumerate tiles vals imms samples target 64 1000))
         (l (%apply-lisp 'synth-enumerate tiles vals imms samples target 64 1000)))
    (list (mapcar #'car c) (equal c l))))

(let ((inc '(:op synth-test-inc :params (a) :okinds (:i64) :body (+ a 1)))
      (add2 '(:op synth-test-add2 :params (a) :okinds (:i64) :body (+ a 2)))
      (mac '(:op synth-test-mac :params (a b c) :okinds (:i64 :i64 :i64) :body (+ a (* b c)))))
  (let ((r (constructed (list inc add2) '(synth-test-inc 5 synth-test-add2 9) nil (lambda (x) (+ x 2)))))
    (format t "a candidate one unit dearer than one found: costs ~S, ~:[not the same~;the same~] both ways~%"
            (first r) (second r)))
  (let ((r (constructed (list inc mac) '(synth-test-inc 1 synth-test-mac 1) '((3 3 3 3 3) (7 7 7 7 7))
                        (lambda (x) (+ x 22)))))
    (format t "a target that needs two loaded constants: costs ~S, ~:[not the same~;the same~] both ways~%"
            (first r) (second r))))
